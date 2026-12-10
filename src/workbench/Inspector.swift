import SwiftUI

struct Inspector:View {
    @ObservedObject var m:Studio
    func control(_ text:String,_ key:WritableKeyPath<Recipe,Int>,_ range:ClosedRange<Double>)->some View {
        let v=m.recipe[keyPath:key]
        return HStack(spacing:8){
            Text(text).frame(width:54,alignment:.leading)
            Slider(value:Binding(get:{Double(m.recipe[keyPath:key])},set:{m.change(key,Int($0.rounded()))}),in:range)
                .accessibilityLabel(text)
            Text(v>0 && range.lowerBound<0 ? "+\(v)":"\(v)").monospacedDigit().frame(width:27,alignment:.trailing)
        }.frame(height:21)
    }
    var rolls:some View{
        VStack(spacing:6){
            HStack{
                Text("胶卷").fontWeight(.medium)
                Tool("搜索胶卷","magnifyingglass"){m.search.toggle();if !m.search{m.query=""}}
                Spacer()
                Toggle("仅看收藏",isOn:$m.starOnly)
            }
            if m.search{
                HStack{TextField("输入胶卷名称或编号",text:$m.query)
                    Tool("收起搜索","xmark.circle.fill"){m.query="";m.search=false}}
            }
            Picker("类型",selection:$m.family){ForEach(["all","negative","bw","slide","cine"],id:\.self){k in Text(familyNames[k]!).tag(k)}}.labelsHidden().frame(width:276).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:5){
                Menu{
                    if m.filtered.isEmpty{Text("没有匹配的胶卷")}
                    ForEach(m.filtered){s in Button((m.stars.contains(s.id) ? "★ ":"")+s.name){m.choose(s.id)}}
                }label:{Text(m.stock.name).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)}
                .help(m.article.summary)
                Tool("胶卷档案","info.circle"){m.presentArticle=true}.help(m.article.summary)
                Tool(m.stars.contains(m.stock.id) ? "取消收藏":"收藏胶卷",m.stars.contains(m.stock.id) ? "star.fill":"star"){m.toggleStar()}.foregroundColor(m.stars.contains(m.stock.id) ? .yellow:.secondary)
            }
        }
    }
    var recipes:some View{
        VStack(alignment:.leading,spacing:6){
            Text("我的配方").fontWeight(.medium)
            Menu("选择已存配方"){
                if m.presets.isEmpty && m.saved.groups.isEmpty {Text("还没有保存的配方")}
                ForEach(m.presets.keys.sorted(),id:\.self){key in Button(key){m.load(key,group:false)}}
                if !m.saved.groups.isEmpty {Divider();ForEach(m.saved.groups.keys.sorted(),id:\.self){key in Button("整组 · "+key){m.load(key,group:true)}}}
            }
            HStack{
                Button{m.presetName="";m.asSet=false;m.savePanel=true}label:{Text("保存配方…").frame(maxWidth:.infinity)}
                Menu("复制到…"){ForEach(0..<3,id:\.self){i in if m.active != i{Button("选片台 "+names[i]){m.copy(to:i)}}}}.frame(width:135)
            }
        }
    }
    var body:some View{
        GeometryReader{g in
            let compact=g.size.height<665
            VStack(spacing:0){
                HStack{
                    Text("编辑选片台").font(.system(size:15,weight:.semibold))
                    Spacer()
                    Picker("编辑选片台",selection:Binding(get:{m.active},set:{m.select($0)})){
                        ForEach(0..<3,id:\.self){i in Text(names[i]).tag(i)}
                    }.labelsHidden().pickerStyle(.segmented).frame(width:132)
                }.padding(.horizontal,16).padding(.vertical,10)
                ScrollView {
                    VStack(alignment:.leading,spacing:compact ? 7:11){
                        rolls
                        VStack(alignment:.leading,spacing:4){
                            Text("相纸 / 放映").fontWeight(.medium)
                            Picker("相纸或放映",selection:Binding(get:{m.recipe.paper},set:{m.change(\.paper,$0)})){
                                ForEach(m.stock.papers(m.recipe.engine)){p in Text(p.name).tag(p.id)}
                            }.labelsHidden().frame(maxWidth:.infinity,alignment:.leading)
                        }
                        VStack(spacing:compact ? 3:6){
                            control("冲洗档位",\.push,-3...3)
                            control("颗粒",\.grain,0...100)
                            control("光晕",\.halo,0...100)
                        }
                        Button{m.reset()}label:{Text("恢复本卷默认值").frame(maxWidth:.infinity)}
                        Divider()
                        recipes
                        VStack(alignment:.trailing,spacing:3){
                            Picker("冲印引擎",selection:Binding(get:{m.recipe.engine},set:{m.engine($0)})){
                                ForEach(["matched","spectral","classic"],id:\.self){e in Text(engineNames[e]!).tag(e)}
                            }
                            Text(m.meters).font(.caption).foregroundColor(.secondary)
                        }
                    }.padding(.horizontal,16).padding(.bottom,6)
                }
                Divider()
                Shelf(m:m,compact:compact)
            }.background(panel)
        }
    }
}
struct ArticleView:View{
    @ObservedObject var m:Studio
    func section(_ title:String,_ s:String)->some View {
        VStack(alignment:.leading,spacing:5){Text(title).fontWeight(.semibold).foregroundColor(blue);Text(s).lineSpacing(4).fixedSize(horizontal:false,vertical:true)}
    }
    var body:some View{
        let a=m.article
        VStack(alignment:.leading,spacing:12){
            Text(m.stock.name).font(.title.bold())
            Text([familyNames[m.stock.family]!,a.iso,a.process].joined(separator:"   ·   ")).foregroundColor(.secondary)
            Divider()
            ScrollView{
                VStack(alignment:.leading,spacing:18){
                    section("沿革",a.history)
                    section("影调与色彩",a.look)
                    section("选片建议",a.usage)
                    if !a.people.isEmpty {section("创作者与作品",a.people)}
                    section("本卷在 AnfangChrome 中的表现",a.proof)
                    ForEach(a.sources,id:\.self){s in
                        if let url=URL(string:s){SwiftUI.Link(destination:url){Label(url.host ?? s,systemImage:"arrow.up.right.square")}.help(s)}
                    }
                }.padding(.trailing,14).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)
            }
            HStack{Spacer();Button("完成"){m.presentArticle=false}.keyboardShortcut(.defaultAction)}
        }.padding(24).frame(width:570,height:530)
    }
}
struct SaveView:View{
    @ObservedObject var m:Studio
    var body:some View{
        let n=m.presetName.trimmingCharacters(in:.whitespacesAndNewlines)
        let exists=m.asSet ? m.saved.groups[n] != nil:m.presets[n] != nil
        VStack(alignment:.leading,spacing:16){
            Text("保存配方").font(.title2.bold())
            Picker("范围",selection:$m.asSet){Text("当前 "+names[m.active]).tag(false);Text("整组 A、B、C").tag(true)}.pickerStyle(.segmented).labelsHidden()
            TextField("配方名称",text:$m.presetName)
            if exists{Text("已有同名配方，保存后将替换原配方。").foregroundColor(.orange)}
            HStack{Spacer();Button("取消"){m.savePanel=false}.keyboardShortcut(.cancelAction);Button(exists ? "替换":"保存"){m.store()}.disabled(n.isEmpty || n.count>80).keyboardShortcut(.defaultAction)}
        }.padding(22).frame(width:370)
    }
}
struct ConfirmView:View{
    @ObservedObject var m:Studio
    var body:some View{
        VStack(alignment:.leading,spacing:13){
            Text("确认冲印").font(.title2.bold())
            Text("\(Set(m.queued.map{$0.image}).count) 张原片  ·  \(m.queued.count) 张成片  ·  "+m.fmt.uppercased()+"  ·  "+m.estimate)
            Divider()
            ForEach(0..<3,id:\.self){i in
                let n=m.queued.filter{$0.slot==i}.count
                if n>0 {HStack{Text(names[i]).bold();Text(m.link.lookup[m.saved.slots[i].id]!.name);Spacer();Text("\(n) 张")}}
            }
            Divider()
            Text("输出文件夹").fontWeight(.medium)
            HStack{Text(m.dir).lineLimit(2).truncationMode(.middle).help(m.dir);Spacer();Button("更改…"){m.pickFolder()}}
            Toggle("回库后与原片堆叠",isOn:$m.stack).disabled(!m.stackAllowed)
            Text(m.stackAllowed ? "成片将自动加入 Lightroom 目录，重名时自动编号。":"成片将自动回库。与原片放在同一文件夹时可堆叠。").font(.callout).foregroundColor(.secondary)
            HStack{Spacer();Button("返回"){m.preferences=false}.keyboardShortcut(.cancelAction);Button("开始冲印"){m.submit();m.runJobs(m.queued)}.keyboardShortcut(.defaultAction)}
        }.padding(24).frame(width:495)
    }
}
struct ProgressBox:View{
    @ObservedObject var m:Studio
    var body:some View{
        VStack(alignment:.leading,spacing:15){
            Text("正在冲印   \(m.completed) / \(m.total)").font(.headline)
            Text(m.progressText).lineLimit(1).truncationMode(.middle)
            ProgressView(value:Double(m.completed),total:Double(max(1,m.total)))
            HStack{Text("已回库的照片会保留。").foregroundColor(.secondary);Spacer();Button(m.cancelling ? "正在停止…":"完成当前张后停止"){m.cancel()}.disabled(m.cancelling)}
        }.padding(22).frame(width:450).background(panel).cornerRadius(12).shadow(radius:18)
    }
}
struct ReportView:View{
    @ObservedObject var m:Studio
    var body:some View{
        VStack(alignment:.leading,spacing:15){
            Text(m.batchTitle).font(.title2.bold())
            Text(m.dir).textSelection(.enabled).foregroundColor(.secondary)
            if !m.failures.isEmpty{
                ScrollView{ForEach(m.failures.indices,id:\.self){i in
                    let t=m.failures[i]
                    Text(m.photos[t.0.image].file+" · "+names[t.0.slot]+"   "+t.1).textSelection(.enabled).padding(.bottom,6)
                }}.frame(maxHeight:190)
            }
            HStack{
                if !m.failures.isEmpty || !m.queued.isEmpty {
                    Button("重试失败及未处理项"){m.runJobs(m.failures.map{$0.0}+m.queued)}
                }
                Spacer();Button("完成"){m.report=false}.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:475)
    }
}
