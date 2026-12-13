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
local function sessionBody(ctx)
    if WIN_ENV then return message('此版本需要 macOS 12 或更高版本。') end
    local catalog=App.activeCatalog()
    local photo=catalog:getTargetPhoto()
    if not photo or photo:getRawMetadata('fileFormat')=='VIDEO' then return message('请先选中一张照片。') end
    local stocks, byId=Library.read(stockPath)
    local prefs=Prefs.prefsForPlugin()
    local destination=prefs.outputFolder
    if not destination or Files.exists(destination)~='directory' then destination=folderPicker(nil) end
    if not destination then return end
    prefs.outputFolder=destination
    local work=child(destination,'.anfangchrome-work-'..UUID.generateUUID())
    assert(Files.createAllDirectories(work),'无法建立冲印工作目录。')
    local sourceFolder=child(work,'source')
    local active,busy,closed=true,false,false
    local function cleanup()
        if Files.exists(sourceFolder)=='directory' then
            for file in Files.files(sourceFolder) do Files.delete(file) end
            Files.delete(sourceFolder)
        end
        if Files.exists(work)=='directory' then
            for file in Files.files(work) do Files.delete(file) end
            Files.delete(work)
        end
    end
    ctx:addCleanupHandler(function() active=false;closed=true;if not busy then cleanup() end end)
    assert(Files.createAllDirectories(sourceFolder),'无法建立临时渲染目录。')
    local props=Binding.makePropertyTable(ctx)
    local f=View.osFactory()
    local master,revision,lastDone=nil,0,-1
    local suppress=false
    local seed=Library.seed(tostring(photo:getRawMetadata('uuid') or photo.localIdentifier or photo:getRawMetadata('path')))
    props.group='all'
    props.engine=({classic='classic',matched='matched',spectral='spectral'})[prefs.engine] or 'matched'
    props.onlyFav=prefs.onlyFav==true and #Library.stockItems(stocks,'all',true,prefs.favorites)>0
    props.zoom='fit';props.x=50;props.y=50;props.format=prefs.format=='tiff' and 'tiff' or 'jpeg'
    props.output=destination
    props.status='正在读取 Lightroom 当前的修改…'
    props.recipeName='';props.recipeChoice=''
    local function changed() if not suppress then revision=revision+1 end end
    local function mediaFor(stock)
        if props.engine~='matched' or not stock.reference then return Library.media[stock.group] end
        local items={{title='默认 · '..stock.reference,value=stock.paper}}
        for _,m in ipairs(stock.choices) do items[#items+1]=m end
        for _,m in ipairs(Library.media[stock.group]) do
            if m.value~=stock.paper then items[#items+1]={title='模拟 · '..m.title,value=m.value} end
        end
        return items
    end
    local function setStock(id,recipe)
        local stock=byId[id]
        if not stock then return end
        local v=recipe or Library.defaults(stock)
        suppress=true
        if recipe then props.engine=recipe.engine or 'classic' end
        props.stock=id; props.mediumItems=mediaFor(stock)
        props.paper=v.paper; props.push=v.push; props.grain=v.grain; props.halo=v.halo
        props.star=(prefs.favorites or {})[id] and '★ 已收藏' or '☆ 收藏胶卷'
        prefs.lastStock=id
        suppress=false; changed()
    end
    local function updateList(preferred)
        local previous=props.stock
        local items=Library.stockItems(stocks,props.group,props.onlyFav,prefs.favorites)
        local selected=nil
        for _,item in ipairs(items) do if item.value==preferred then selected=preferred end end
        selected=selected or (items[1] and items[1].value)
        suppress=true;props.stockItems=items;props.hasStock=selected~=nil;suppress=false
        if selected then
            if selected~=previous or not props.paper then setStock(selected)
            else
                suppress=true;props.stock=selected;suppress=false
                props.star=(prefs.favorites or {})[selected] and '★ 已收藏' or '☆ 收藏胶卷';changed()
            end
        else
            suppress=true; props.stock=nil;props.mediumItems={};props.paper=nil;props.star='☆ 收藏胶卷'
            props.after=nil;props.status='这个列表没有胶卷。取消筛选后可收藏胶卷。';suppress=false;changed()
        end
    end
    local function recipeItems()
        local out={{title='选择已存配方…',value=''}}
        local names={}
        for name,rec in pairs(prefs.recipes or {}) do
            if Library.validRecipe(rec,byId) then names[#names+1]=name end
        end
        table.sort(names)
        for _,name in ipairs(names) do out[#out+1]={title=name,value=name} end
        props.recipeItems=out
    end
    updateList(prefs.lastStock);recipeItems()
    props:addObserver('group',function()
        if suppress then return end
        if props.group=='measured' then props.engine='matched' end
        updateList(props.stock)
    end)
    props:addObserver('onlyFav',function() if not suppress then prefs.onlyFav=props.onlyFav;updateList(props.stock) end end)
    props:addObserver('stock',function(_,_,id) if not suppress and id and byId[id] then setStock(id) end end)
    props:addObserver('engine',function()
        if suppress then return end
        if byId[props.stock] then
            local st=byId[props.stock]
            local restore=props.engine~='matched' and (props.paper or ''):sub(1,3)=='fp_'
            suppress=true
            props.mediumItems=mediaFor(st)
            if restore or not props.paper then props.paper=st.paper end
            suppress=false
        end
        changed()
    end)
    for _,k in ipairs({'paper','push','grain','halo','zoom','x','y'}) do props:addObserver(k,changed) end
    props:addObserver('recipeChoice',function(_,_,name)
        if suppress or not name or name=='' then return end
        local v=(prefs.recipes or {})[name]
        if not Library.validRecipe(v,byId) then return end
        suppress=true;props.group='all';props.onlyFav=false;prefs.onlyFav=false;suppress=false
        updateList(v.stock);setStock(v.stock,v);props.recipeName=name
        props.recipeChoice=''
    end)
    local function favorite()
        if not byId[props.stock] then return end
        Library.toggleFavorite(prefs,props.stock)
        updateList(props.stock)
    end
    local function saveRecipe()
        local name=(props.recipeName or ''):match('^[ \t\r\n]*(.-)[ \t\r\n]*$')
        if name=='' then return message('先给配方取个名字。') end
        local rec=Library.snapshot(props)
        if not Library.validRecipe(rec,byId) then return end
        if (prefs.recipes or {})[name] and Dialogs.confirm('覆盖同名配方？',name,'覆盖','取消')~='ok' then return end
        local updated=Library.copy(prefs.recipes)
        updated[name]=rec; prefs.recipes=updated;recipeItems();props.status='已保存配方「'..name..'」。'
    end
    local function render(input,output,v,mode,fmt)
        run({'render',input,output,stockPath,v.stock,v.paper,v.push,v.grain,v.halo,seed,mode,fmt,Library.engineFor(v,byId)},work)
    end
    local cachedView,base,left,shownLeft,shownAfter=nil,nil,nil,nil,nil
    local serial=0
    local function file(label,extension)
        serial=serial+1;return child(work,label..serial..extension)
    end
    local function discard(path) if path and Files.exists(path) then Files.delete(path) end end
    local function preview(r)
        if not master then master=currentRendering(photo,sourceFolder) end
        if not active or not props.hasStock then return end
        local v=Library.snapshot(props)
        local zoom=props.zoom
        local x=zoom=='fit' and 50 or props.x
        local y=zoom=='fit' and 50 or props.y
        local key=string.format('%s/%g/%g',zoom,x,y)
        if key~=cachedView then
            local newBase,newLeft=file('cache','.tif'),file('before','.jpg')
            run({'prepare',master,newBase,newLeft,zoom,x/100,y/100},work)
            discard(base)
            if left~=shownLeft then discard(left) end
            base,left,cachedView=newBase,newLeft,key
        end
        if not active or revision~=r then return end
        local after=file('after','.jpg')
        render(base,after,v,'proof','jpeg')
        local sameView=props.zoom==zoom and (zoom=='fit' or (props.x==x and props.y==y))
        if active and sameView and props.stock==v.stock and props.paper==v.paper and props.engine==v.engine and revision==r then
            local oldLeft,oldAfter=shownLeft,shownAfter
            props.before=left;props.after=after
            shownLeft,shownAfter=left,after
            if oldLeft~=left then discard(oldLeft) end
            discard(oldAfter)
            local status=zoom=='fit' and '整幅预览' or '100% 局部预览'
            local st=byId[v.stock]
            if v.engine=='matched' then
                local m=st.process[v.paper]
                if Library.measured(st,v.paper,v.push) then
                    status=status..' · 同卷同档实测 · '..m.name
                elseif math.abs(v.push)>2 then
                    status=status..' · 超出实测档位，按模型外推'
                elseif m then
                    status=status..' · 参考同类实测推算 · '..m.name
                else status=status..' · 模拟介质，模型推算' end
            end
            props.status=status
        else discard(after) end
    end
    busy=true
    Tasks.startAsyncTask(function()
        local ok,err=Tasks.pcall(function()
            while active do
                if props.hasStock and revision~=lastDone then
                    Tasks.sleep(0.10)
                    if active and props.hasStock then
                        local r=revision
                        props.status=master and '正在更新预览…' or '正在读取 Lightroom 当前的修改…'
                        local success,why=Tasks.pcall(preview,r)
                        if active and not success then props.after=nil;props.status='预览失败：'..tostring(why) end
                        lastDone=r
                    end
                else Tasks.sleep(0.08) end
            end
        end)
        busy=false
        if closed then cleanup();return end
        if not active then return end
        if not ok then props.status='预览失败：'..tostring(err) end
    end)
    local function text(label) return f:static_text{title=label} end
    local function popup(key,items)
        return f:popup_menu{value=bind(key),items=items,width=208}
    end
    local function slider(label,key,lo,hi)
        local display=bind{key=key,transform=function(value)
            if type(value)~='number' then return '' end
            return string.format(key=='push' and value>0 and '+%.0f' or '%.0f',value)
        end}
        return f:row{text(label),f:slider{value=bind(key),min=lo,max=hi,integral=true,width=113},
            f:static_text{title=display,width=32,alignment='right'}}
    end
    local function previewBox(title,key)
        return f:column{spacing=4,text(title),
            f:picture{value=bind(key),width=352,height=300,frame_width=1}}
    end
    local content=f:column{bind_to_object=props,spacing=7,
        f:row{spacing=10,
            f:column{spacing=9,f:row{spacing=8,previewBox('冲印前','before'),previewBox('冲印后','after')},
                f:row{text('同步查看'),f:popup_menu{value=bind('zoom'),items={{title='整幅',value='fit'},{title='100% 局部',value='detail'}}},
                    slider('水平','x',0,100),slider('垂直','y',0,100)},
                f:row{spacing=8,text('冲印引擎'),f:popup_menu{value=bind('engine'),width=153,
                    items={{title='实测优先 · 1.0.2',value='matched'},{title='光谱 · 81 波段',value='spectral'},{title='经典',value='classic'}}},
                    f:static_text{title=bind('status'),width=450,height_in_lines=2}}},
            f:column{spacing=5,
                popup('group',Library.groups),f:checkbox{title='仅看收藏',value=bind('onlyFav')},
                popup('stock',bind('stockItems')),f:push_button{title=bind('star'),enabled=bind('hasStock'),action=favorite},
                text('相纸 / 放映'),popup('paper',bind('mediumItems')),
                slider('冲洗档位','push',-3,3),slider('颗粒','grain',0,100),slider('光晕','halo',0,100),
                f:push_button{title='恢复本卷默认值',enabled=bind('hasStock'),action=function() setStock(props.stock) end},
                text('我的配方'),popup('recipeChoice',bind('recipeItems')),
                f:row{f:edit_field{value=bind('recipeName'),immediate=true,width=115},
                    f:push_button{title='保存配方',enabled=bind('hasStock'),action=saveRecipe}},
                text('成片格式'),popup('format',{{title='JPEG · 高质量',value='jpeg'},{title='TIFF · 16 位',value='tiff'}})}},
        f:row{text('保存到'),f:static_text{title=bind('output'),truncation='head',width=580},
            f:push_button{title='更改位置…',action=function()
                local folder=folderPicker(props.output)
                if folder then props.output=folder;prefs.outputFolder=folder end
            end}}}
    local result=Dialogs.presentModalDialog{title='AnfangChrome 胶片冲印',contents=content,actionVerb='冲印',cancelVerb='取消'}
    active=false
    while busy do Tasks.sleep(0.05) end
    if result~='ok' then return end
    local v=Library.snapshot(props)
    if not Library.validRecipe(v,byId) then return message('本次没有选中胶卷。') end
    if not master then master=currentRendering(photo,sourceFolder) end
    if Files.exists(props.output)~='directory' then error('输出文件夹已离线，请重新选择。') end
    local baseName=Path.removeExtension(Path.leafName(photo:getRawMetadata('path')))
    local ext=props.format=='tiff' and '.tif' or '.jpg'
    local target=Files.chooseUniqueFileName(child(props.output,baseName..'-'..v.stock..ext))
    render(master,target,v,'full',props.format)
    prefs.format=props.format; prefs.engine=v.engine
    local added=false
    local ok,err=Tasks.pcall(function()
        catalog:withWriteAccessDo('添加胶片成片',function()
            added=catalog:addPhoto(target)~=nil
        end,{timeout=15})
    end)
    if not ok or not added then return message('成片已保存，目录导入未完成。',target..'\n'..tostring(err or '请在 Lightroom 中导入此文件。')) end
    message('冲印完成，成片已加入目录。',target)
end
Tasks.startAsyncTask(function()
    Context.callWithContext('AnfangChrome',function(ctx)
        Dialogs.attachErrorDialogToFunctionContext(ctx)
        sessionBody(ctx)
    end)
end)
