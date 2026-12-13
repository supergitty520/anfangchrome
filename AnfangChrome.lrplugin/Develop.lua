local App = import 'LrApplication'
local Binding = import 'LrBinding'
local Context = import 'LrFunctionContext'
local Dialogs = import 'LrDialogs'
local Export = import 'LrExportSession'
local Files = import 'LrFileUtils'
local Path = import 'LrPathUtils'
local Prefs = import 'LrPrefs'
local Tasks = import 'LrTasks'
local UUID = import 'LrUUID'
local View = import 'LrView'
local Library = require 'Library'

local child, bind = Path.child, View.bind
local stockPath = child(_PLUGIN.path,'Stocks.tsv')
local executable = child(_PLUGIN.path,'film-render')
local function message(text, detail) Dialogs.message(text, detail or '', 'info') end
local function folderPicker(initial)
    local picked=Dialogs.runOpenPanel {title='选择冲印成片的文件夹', prompt='使用此文件夹',
        canChooseFiles=false,canChooseDirectories=true,canCreateDirectories=true,
        allowsMultipleSelection=false,initialDirectory=initial}
    return picked and picked[1]
end
local function run(args, folder)
    local cmd={Library.quote(executable)}
    for _,v in ipairs(args) do cmd[#cmd+1]=Library.quote(v) end
    local log=child(folder,'render-error.txt')
    local rc=Tasks.execute(table.concat(cmd,' ')..' 2>'..Library.quote(log))
    if rc~=0 then
        local f=io.open(log,'r')
        local reason=f and f:read(450) or ''
        if f then f:close() end
        error('冲印程序返回 '..tostring(rc)..'。 '..(reason or ''))
    end
end
local function currentRendering(photo,folder)
    local session=Export{photosToExport={photo},exportSettings={
        LR_export_destinationType='specificFolder', LR_export_destinationPathPrefix=folder,
        LR_export_useSubfolder=false, LR_format='TIFF', LR_tiff_bitDepth=16,
        LR_export_colorSpace='ProPhotoRGB', LR_tiff_compressionMethod='compressionMethod_None',
        LR_size_doConstrain=false, LR_outputSharpeningOn=false, LR_useWatermark=false,
        LR_reimportExportedPhoto=false, LR_collisionHandling='rename', LR_renamingTokensOn=false,
        LR_export_postProcessing='doNothing', LR_export_useParentFolder=false,
    }}
    for _,rendition in session:renditions() do
        local ok,path=rendition:waitForRender()
        if not ok then error('Lightroom 无法生成当前照片的 TIFF：'..tostring(path)) end
        return path
    end
    error('Lightroom 未返回所选照片。')
end
-- The native workbench owns the UI. Lightroom alone exports masters and writes its catalog.
local function read(path)
    local f=io.open(path,'rb')
    if not f then return nil end
    local s=f:read('*a'); f:close(); return s
end
local function write(path,s)
    local tmp=path..'.part'
    local f=assert(io.open(tmp,'wb'))
    assert(f:write(s));assert(f:close())
    assert(Files.move(tmp,path),'无法提交选片台请求')
end
local function escape(s)
    return (tostring(s):gsub('[%%\r\n\t]',function(c)return string.format('%%%02X',c:byte())end))
end
local function fields(s)
    local a={}
    for v in (s..'\t'):gmatch('([^\t]*)\t') do
        a[#a+1]=(v:gsub('%%(%x%x)',function(n)return string.char(tonumber(n,16))end))
    end
    return a
end
local function row(...)
    local a={...}
    for i,v in ipairs(a) do a[i]=escape(v) end
    return table.concat(a,'\t')
end
local function session(ctx)
    local catalog=App.activeCatalog()
    local current=catalog:getTargetPhoto()
    if not current then return message('请先选中一张或多张照片。') end
    local photos,seen={},{}
    local function include(p)
        if p and not seen[p.localIdentifier] and p:getRawMetadata('fileFormat')~='VIDEO' then
            seen[p.localIdentifier]=true;photos[#photos+1]=p
        end
    end
    include(current)
    for _,p in ipairs(catalog:getTargetPhotos()) do include(p) end
    if #photos==0 then return message('请选中静态照片。') end
    local _,byId=Library.read(stockPath)
    local prefs=Prefs.prefsForPlugin()
    local destination=prefs.outputFolder
    if not destination or Files.exists(destination)~='directory' then destination=folderPicker(nil) end
    if not destination then return end
    prefs.outputFolder=destination
    local work=child(destination,'.anfangchrome-work-'..UUID.generateUUID())
    local source=child(work,'source')
    assert(Files.createAllDirectories(source),'无法创建选片台工作目录')
    local function clearFolder(folder)
        if Files.exists(folder)=='directory' then
            for file in Files.files(folder) do Files.delete(file) end
        end
    end
    ctx:addCleanupHandler(function()
        clearFolder(source);Files.delete(source);clearFolder(work);Files.delete(work)
    end)
    local order={row('init',destination,prefs.format or 'jpeg',prefs.lastStock or 'P400',prefs.engine or 'matched')}
    local seeds,paths={},{}
    for i,p in ipairs(photos) do
        local path=p:getRawMetadata('path')
        paths[i]=path;seeds[i]=Library.seed(tostring(p:getRawMetadata('uuid') or p.localIdentifier))
        local size=p:getRawMetadata('croppedDimensions') or {}
        order[#order+1]=row('photo',Path.leafName(path),seeds[i],size.width or 0,size.height or 0,Path.parent(path))
    end
    for k,star in pairs(prefs.favorites or {}) do if star and byId[k] then order[#order+1]=row('star',k) end end
    for k,v in pairs(prefs.recipes or {}) do
        if Library.validRecipe(v,byId) then order[#order+1]=row('preset',k,v.stock,v.paper,v.push,v.grain,v.halo,v.engine or 'classic') end
    end
    if prefs.workbench25 then write(child(work,'session.json'),prefs.workbench25) end
    write(child(work,'manifest'),table.concat(order,'\n'))
    local master,loaded
    local function prepare(i)
        if loaded==i and master and Files.exists(master) then return master end
        loaded=nil;master=nil;clearFolder(source)
        master=currentRendering(photos[i],source);loaded=i
        return master
    end
    local pending={}
    local function handle(a)
        assert(App.activeCatalog():getPath()==catalog:getPath(),'Lightroom 目录已切换，请重新打开选片台。')
        local i=tonumber(a[2])
        local photo=assert(photos[i],'没有这张照片')
        if a[1]=='master' then return prepare(i) end
        assert(a[1]=='print' and (a[3]=='jpeg' or a[3]=='tiff') and a[4]:match('^[ABC]$'),'输出参数错误')
        local v={stock=a[5],paper=a[6],push=tonumber(a[7]),grain=tonumber(a[8]),halo=tonumber(a[9]),engine=a[10]}
        assert(Library.validRecipe(v,byId),'无效配方')
        local folder=a[11]
        assert(folder:sub(1,1)=='/' and Files.exists(folder)=='directory','输出目录已离线')
        local stack=a[12]=='yes'
        if stack then assert(Path.parent(paths[i])==folder,'自动堆叠要求成片与原片在同一文件夹。') end
        local key=table.concat(a,'\t')
        local target=pending[key]
        if not target or not Files.exists(target) then
            local input=prepare(i)
            local name=Path.removeExtension(Path.leafName(paths[i]))
            local ext=a[3]=='jpeg' and '.jpg' or '.tif'
            local label=byId[v.stock].name:gsub('[^%w%-]','')
            target=Files.chooseUniqueFileName(child(folder,name..'-'..a[4]..'-'..label..ext))
            run({'render',input,target,stockPath,v.stock,v.paper,v.push,v.grain,v.halo,seeds[i],'full',a[3],v.engine},work)
            pending[key]=target
        end
        local added=catalog:findPhotoByPath(target)
        if not added then
            local ok,why=Tasks.pcall(function()
                catalog:withWriteAccessDo('AnfangChrome 添加冲印成片',function()
                    if stack then added=catalog:addPhoto(target,photo,'below') else added=catalog:addPhoto(target) end
                end,{timeout=15})
            end)
            if not ok or not added then error('已保存，回库失败。重试可仅补回库。'..target..'  '..tostring(why or '')) end
        end
        pending[key]=nil
        return target
    end
    local app=child(_PLUGIN.path,'AnfangChrome Studio.app/Contents/MacOS/AnfangChromeStudio')
    local result=nil
    local req,reply=child(work,'request'),child(work,'response')
    local running=child(work,'studio.log')
    Tasks.startAsyncTask(function()
        local ok,code=Tasks.pcall(function()
            return Tasks.execute(Library.quote(app)..' '..Library.quote(work)..' '..Library.quote(_PLUGIN.path)..' >'..Library.quote(running)..' 2>&1')
        end)
        result=ok and code or -1
    end)
    while result==nil do
        local request=read(req)
        if request and not Files.exists(reply) then
            Files.delete(req)
            local ok,v=Tasks.pcall(handle,fields(request))
            write(reply,row(ok and 'ok' or 'error',tostring(v)))
        end
        Tasks.sleep(.05)
    end
    local saved=read(child(work,'updated.json'))
    if saved and #saved>1 then prefs.workbench25=saved end
    local changes=read(child(work,'prefs'))
    if changes then
        local stars,recipes={},Library.copy(prefs.recipes)
        for line in changes:gmatch('[^\n]+') do
            local t=fields(line)
            if t[1]=='star' and byId[t[2]] then stars[t[2]]=true
            elseif t[1]=='preset' then
                local rec={stock=t[3],paper=t[4],push=tonumber(t[5]),grain=tonumber(t[6]),halo=tonumber(t[7]),engine=t[8]}
                if Library.validRecipe(rec,byId) then recipes[t[2]]=rec end
            elseif t[1]=='options' and byId[t[2]] then
                prefs.lastStock=t[2];prefs.format=t[3];prefs.engine=t[4];prefs.outputFolder=t[5]
            end
        end
        prefs.favorites=stars;prefs.recipes=recipes
    end
    if result~=0 then message('选片台未正常关闭。可从双画面菜单继续冲印。',(read(running) or ''):sub(-420)) end
end
Tasks.startAsyncTask(function()
    Context.callWithContext('AnfangChrome 选片台',function(ctx)
        Dialogs.attachErrorDialogToFunctionContext(ctx)
        session(ctx)
    end)
end)
