-- Integration of the real menu script with a small cooperative SDK test double.
local root=assert(arg[1])
package.path=root..'/?.lua;'..package.path
local lib=require 'Library'
local prefs,fs,queue,imports,round,props={},{},{},{},0,nil
prefs.onlyFav=true
prefs.favorites={NONE=true}
local renders,masters,picks=0,0,0
local function observable()
    local values,watch={},{}
    local obj={addObserver=function(_,k,fn) watch[k]=watch[k] or {};table.insert(watch[k],fn) end}
    return setmetatable(obj,{__index=values,__newindex=function(_,k,v)
        if v==values[k] then return end
        values[k]=v;for _,fn in ipairs(watch[k] or {})do fn(obj,k,v) end
    end})
end
local tasks={sleep=coroutine.yield}
function tasks.startAsyncTask(fn) queue[#queue+1]=coroutine.create(fn) end
function tasks.pcall(fn,...)
    local co=coroutine.create(fn);local args={...}
    while true do
        local r={coroutine.resume(co,unpack(args))}
        if not r[1] or coroutine.status(co)=='dead' then return unpack(r) end
        coroutine.yield();args={}
    end
end
local used={}
function tasks.execute(cmd)
    assert(cmd:find('film%-render'))
    if cmd:find("'render'") then
        assert(cmd:find("'"..props.engine.."' 2>"))
        used[props.engine]=true
    end
    renders=renders+1;return 0
end
local function paths(dir)
    local a={};for p,t in pairs(fs)do if t=='file' and p:match('^(.+)/[^/]+$')==dir then a[#a+1]=p end end
    local i=0;return function()i=i+1;return a[i] end
end
local photo={getRawMetadata=function(_,k)return ({uuid='synthetic',fileFormat='RAW',path='/virtual/fixture.CR2'})[k] end}
local catalog={getTargetPhoto=function()return photo end,withWriteAccessDo=function(_,n,fn)fn()end,
    addPhoto=function(_,p)imports[#imports+1]=p;return {} end}
local view={bind=function(k)return {bound=k} end}
function view.osFactory()
    return setmetatable({},{__index=function(_,k)return function(_,a)a.kind=k;return a end end})
end
local function button(tree,title)
    if tree.kind=='push_button' and (tree.title==title or type(tree.title)=='table' and props[tree.title.bound]==title) then return tree.action end
    for _,v in ipairs(tree) do if type(v)=='table' then local fn=button(v,title);if fn then return fn end end end
end
local dialogs={runOpenPanel=function()picks=picks+1;fs['/out']='directory';return {'/out'} end,
    message=function()end,confirm=function()return 'ok' end,attachErrorDialogToFunctionContext=function()end}
function dialogs.presentModalDialog(args)
    local function press(label)assert(button(args.contents,label),label)()end
    for i=1,12 do coroutine.yield() end
    assert(props.before and props.after)
    if round==1 then
        assert(#props.stockItems==48 and props.engine=='matched')
        props.group='measured'
        assert(#props.stockItems==48 and props.engine=='matched')
        props.stock='P400'
        for i=1,12 do coroutine.yield() end
        assert(used.matched and props.status:find('Endura Premier'))
        props.paper='fp_pe'; props.push=1
        for i=1,12 do coroutine.yield() end
        assert(props.status:find('推算'))
        props.push=0
        for i=1,12 do coroutine.yield() end
        assert(props.status:find('同卷同档实测'))
        props.recipeName='实测纸张';press('保存配方')
        assert(prefs.recipes['实测纸张'].paper=='fp_pe')
        props.engine='spectral'
        assert(props.paper=='matte')
        for i=1,12 do coroutine.yield() end
        assert(used.spectral)
        props.engine='matched'
        props.recipeName='校准彩负';press('保存配方')
        assert(prefs.recipes['校准彩负'].engine=='matched')
        props.group='all'
        props.engine='classic'
        for i=1,12 do coroutine.yield() end
        assert(used.classic)
        props.engine='spectral'
        props.stock='X400';assert(props.paper=='silver')
        props.halo=44;press('☆ 收藏胶卷');assert(prefs.favorites.X400 and props.halo==44)
        props.stock='P400';press('☆ 收藏胶卷');props.onlyFav=true;assert(#props.stockItems==2)
        props.stock='X400';props.halo=63;props.recipeName='我的黑白';press('保存配方')
        assert(prefs.recipes['我的黑白'].halo==63 and prefs.recipes['我的黑白'].engine=='spectral')
        local old=lib.copy(prefs.recipes['我的黑白'])
        old.engine=nil
        prefs.recipes['旧版黑白']=old
        assert(lib.validRecipe(old,{X400={group='bw'}}))
        old=lib.copy(old);old.engine='typo'
        assert(not lib.validRecipe(old,{X400={group='bw'}}))
        props.stock='P400';press('★ 已收藏');assert(#props.stockItems==1 and props.stock=='X400' and not prefs.favorites.P400)
        props.zoom='detail';props.x=32;props.y=60
        for i=1,12 do coroutine.yield() end
        assert(props.status=='100% 局部预览')
        return 'cancel'
    end
    assert(props.onlyFav and #props.stockItems==1 and props.stock=='X400')
    press('★ 已收藏');assert(not props.hasStock and #props.stockItems==0 and not props.stock)
    props.onlyFav=false;assert(#props.stockItems==48)
    props.group='slide';assert(#props.stockItems==10)
    props.recipeChoice='校准彩负';assert(props.engine=='matched' and props.stock=='P400')
    props.recipeChoice='旧版黑白';assert(props.engine=='classic')
    props.recipeChoice='我的黑白';assert(props.engine=='spectral')
    assert(props.stock=='X400' and props.halo==63 and props.group=='all')
    press('恢复本卷默认值');assert(props.halo==11)
    props.format='tiff';return 'ok'
end
local sdk={LrApplication={activeCatalog=function()return catalog end},LrBinding={makePropertyTable=function()props=observable();return props end},
    LrDialogs=dialogs,LrTasks=tasks,LrView=view,LrPrefs={prefsForPlugin=function()return prefs end},LrUUID={generateUUID=function()return 'session-'..round end},
    LrPathUtils={child=function(p,q)return p..'/'..q end,leafName=function(p)return p:match('[^/]+$')end,removeExtension=function(p)return (p:gsub('%.[^.]*$','')) end},
    LrFileUtils={exists=function(p)return fs[p]end,createAllDirectories=function(p)fs[p]='directory';return true end,delete=function(p)fs[p]=nil;return true end,
        files=paths,chooseUniqueFileName=function(p)return p end},
    LrFunctionContext={callWithContext=function(_,fn)local cleaners={};fn({addCleanupHandler=function(_,f)cleaners[#cleaners+1]=f end})
        for _,f in ipairs(cleaners) do f() end end},
    LrExportSession=function(opts)
        local s=opts.exportSettings;assert(s.LR_tiff_bitDepth==16 and s.LR_export_colorSpace=='ProPhotoRGB')
        local p=s.LR_export_destinationPathPrefix..'/synthetic.tif'
        return {renditions=function()return ipairs({{waitForRender=function()masters=masters+1;fs[p]='file';return true,p end}})end}
    end}
function import(k)return assert(sdk[k],k)end
_PLUGIN={path=root}
for i=1,2 do
    round=i;assert(loadfile(root..'/ClassicWindow.lua'))()
    for _=1,230 do for _,co in ipairs(queue)do if coroutine.status(co)~='dead' then
        local ok,why=coroutine.resume(co);assert(ok,why) end end end
    for _,co in ipairs(queue)do assert(coroutine.status(co)=='dead')end
    for p in pairs(fs)do assert(not p:find('.anfangchrome-work-',1,true))end
    queue={}
end
assert(#imports==1 and imports[1]=='/out/fixture-X400.tif' and picks==1 and masters==2 and renders>=5)
local _,byId=lib.read(root..'/Stocks.tsv')
assert(lib.engineFor({stock='P400',engine='matched'},byId)=='matched')
assert(lib.engineFor({stock='EK10',engine='matched'},byId)=='matched')
assert(lib.engineFor({stock='EK10',engine='classic'},byId)=='classic')
assert(lib.measured(byId.P400,'matte',2) and lib.measured(byId.P400,'fp_pe',0))
assert(not lib.measured(byId.P400,'fp_pe',1) and not lib.measured(byId.P400,'matte',3))
assert(not lib.measured(byId.EK10,'gloss',1))
assert(lib.measured(byId.HP5P,'fp_wt',-1) and #byId.P400.choices==9)
assert(lib.quote("a'b")=="'a'\\''b'")
print('PASS: simulated SDK sessions, persistent favorites, filters, presets, previews, cancellation, cleanup and import')
