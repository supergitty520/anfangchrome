local M = {}
M.media = {
    negative = {{title='光面彩纸',value='gloss'}, {title='哑光彩纸',value='matte'}},
    bw = {{title='中性银盐纸',value='silver'}, {title='暖调纤维纸',value='fiber'}},
    slide = {{title='灯箱',value='lightbox'}, {title='暖光投影',value='projector'}},
    cine = {{title='电影正片',value='cinema'}, {title='中性放映',value='neutral'}},
}
M.groups = { {title='全部类型',value='all'}, {title='实测校色 · 91 款',value='measured'}, {title='彩色负片',value='negative'},
    {title='黑白胶卷',value='bw'}, {title='彩色反转片',value='slide'}, {title='电影胶片',value='cine'} }

function M.read(path)
    local f = assert(io.open(path,'r'))
    local list, byId = {}, {}
    f:read('*l')
    for line in f:lines() do
        local v = {}
        for token in line:gmatch('[^\t\r\n]+') do v[#v+1] = token end
        assert(#v==13 and not byId[v[1]] and M.media[v[3]], '胶卷表无效')
        local stock = {id=v[1], name=v[2], group=v[3], grain=assert(tonumber(v[9])),
            halo=assert(tonumber(v[10])), paper=v[11]}
        list[#list+1], byId[stock.id] = stock, stock
    end
    f:close()
    local profiles=assert(io.open((path:gsub('Stocks%.tsv$','Profiles.tsv')),'r'))
    for line in profiles:lines() do
        local key,reference,medium=line:match('^([^%s]+)	([^	]+)	([^%s]+)')
        assert(key and byId[key] and byId[key].paper==medium and not byId[key].reference,'校色索引无效')
        byId[key].reference=reference
    end
    profiles:close()
    local process=assert(io.open((path:gsub('Stocks%.tsv$','Process.tsv')),'r'))
    for row in process:lines() do
        local key,code,name,base,stops=row:match('^(%w+)\t(%l%l)\t([^\t]+)\t([01])\t([^%s]+)')
        local st=assert(byId[key],'冲印索引无效')
        st.process=st.process or {}
        st.choices=st.choices or {}
        local uid=base=='1' and st.paper or ('fp_'..code)
        assert(not st.process[uid] and (base~='1' or name==st.reference),'相纸索引重复或错配')
        local ref={name=name,direct={}}
        for n in stops:gmatch('%-?%d+') do ref.direct[tonumber(n)]=true end
        st.process[uid]=ref
        if base~='1' then table.insert(st.choices,{title=name,value=uid}) end
    end
    process:close()
    for _,st in ipairs(list) do assert(st.process and st.process[st.paper].direct[0],'标准档缺少实测数据') end
    table.sort(list,function(a,b) return a.name<b.name end)
    return list, byId
end

-- Assign fresh tables to LrPrefs so edits survive a Lightroom restart.
function M.copy(t)
    local out={}
    for k,v in pairs(t or {}) do out[k]=v end
    return out
end
function M.toggleFavorite(prefs,id)
    local nextSet=M.copy(prefs.favorites)
    if nextSet[id] then nextSet[id]=nil else nextSet[id]=true end
    prefs.favorites=nextSet
end
function M.stockItems(stocks, group, favoritesOnly, favorites)
    local items={}
    for _,s in ipairs(stocks) do
        local star=(favorites or {})[s.id]
        if (group=='all' or s.group==group or (group=='measured' and s.reference)) and (not favoritesOnly or star) then
            items[#items+1]={title=(star and '★ ' or '')..s.name,value=s.id}
        end
    end
    return items
end
function M.defaults(stock)
    return {stock=stock.id,paper=stock.paper,push=0,grain=stock.grain,halo=stock.halo}
end
function M.engineFor(v,byId)
    if v.engine=='matched' and not byId[v.stock].reference then return 'spectral' end
    return v.engine or 'classic'
end
function M.snapshot(p)
    return {engine=p.engine or 'spectral',stock=p.stock,paper=p.paper,push=p.push,grain=p.grain,halo=p.halo}
end
function M.measured(st,paper,push)
    local r=st.process and st.process[paper]
    return r and r.direct[push] or false
end
function M.validRecipe(v,stocks)
    if type(v)~='table' or not stocks[v.stock] then return false end
    if v.engine~=nil and v.engine~='classic' and v.engine~='spectral' and v.engine~='matched' then return false end
    local okay=v.engine=='matched' and stocks[v.stock].process and stocks[v.stock].process[v.paper]~=nil
    for _,m in ipairs(M.media[stocks[v.stock].group]) do if m.value==v.paper then okay=true end end
    local function valid(n,lo,hi) return type(n)=='number' and n>=lo and n<=hi end
    return okay and valid(v.push,-3,3) and valid(v.grain,0,100) and valid(v.halo,0,100)
end
function M.seed(id)
    local n=5381
    for i=1,#id do n=(n*33+id:byte(i))%2147483647 end
    return n
end
function M.quote(s)
    return "'"..tostring(s):gsub("'","'\\''").."'"
end
return M
