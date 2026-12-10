import SwiftUI
import AppKit

let blue=Color(red:0.27,green:0.62,blue:1)
let base=Color(white:0.087),panel=Color(white:0.145)
struct Tool:View {
    var title:String,symbol:String,action:()->Void
    init(_ title:String,_ symbol:String,_ action:@escaping ()->Void){self.title=title;self.symbol=symbol;self.action=action}
    var body:some View{
        Button(action:action){ Image(systemName:symbol).font(.system(size:14,weight:.medium)).frame(width:23,height:23).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(title).accessibilityLabel(title)
    }
}
struct Header:View {
    @ObservedObject var m:Studio
    var body:some View {
        HStack(spacing:12){
            Text("AnfangChrome").font(.system(size:17,weight:.bold))
            Text("选片台").foregroundColor(.secondary)
            Divider().frame(height:17)
            Tool("上一张","chevron.left"){m.go(m.index-1)}.disabled(m.index==0)
            Text("\(m.index+1) / \(m.photos.count)").monospacedDigit()
            Tool("下一张","chevron.right"){m.go(m.index+1)}.disabled(m.index==m.photos.count-1)
            Text(m.photos[m.index].file).lineLimit(1).frame(minWidth:18,alignment:.leading).truncationMode(.middle).foregroundColor(.secondary)
            Spacer(minLength:3)
            if m.isUpdating {ProgressView().controlSize(.small)}
            if m.focus==nil {Label("同步查看",systemImage:"link").font(.callout).foregroundColor(.secondary)}
            PixelRuler(v:m.view).layoutPriority(0)
            ZoomControls(m:m).layoutPriority(1)
            Tool(m.focus==nil ? "单幅查看":"返回四宫格",m.focus==nil ? "arrow.up.left.and.arrow.down.right":"square.grid.2x2"){m.toggleFocus(m.focus ?? (m.active+1))}
        }.padding(.leading,82).padding(.trailing,18).frame(height:51).background(Color(white:0.16))
    }
}
struct Cell:View {
    @ObservedObject var m:Studio
    let i:Int
    var selected:Bool{i==m.active+1}
    var body:some View{
        VStack(spacing:0){
            HStack(spacing:9){
                if i==0 {Image(systemName:"camera");Text("原片").fontWeight(.semibold);Text("Lightroom 当前调整").font(.callout).foregroundColor(.secondary)}
                else{
                    let r=m.saved.slots[i-1]
                    Text(names[i-1]).font(.system(size:12,weight:.bold)).frame(width:21,height:19).background(selected ? blue:Color(white:0.3)).cornerRadius(4)
                    Text(m.link.lookup[r.id]!.name).fontWeight(.medium).lineLimit(1);if m.stars.contains(r.id){Image(systemName:"star.fill").foregroundColor(.yellow)}
                    if r.push != 0 {Text(String(format:"%+d",r.push)).foregroundColor(.secondary)}
                    Spacer(minLength:0)
                    if selected {Text("编辑中").font(.callout).foregroundColor(blue)}
                }
                if i==0{Spacer()}
                Tool(m.focus==nil ? "放大此画面":"返回四宫格",m.focus==nil ? "arrow.up.left.and.arrow.down.right":"square.grid.2x2"){m.toggleFocus(i)}.foregroundColor(.secondary)
            }.padding(.horizontal,11).frame(height:34).background(selected ? blue.opacity(0.15):Color(white:0.14))
                .contentShape(Rectangle()).onTapGesture{if i>0{m.select(i-1)}}
            GeometryReader{g in
                ZStack {
                    Color(white:0.055)
                    if let im=m.overview[i],m.shown[i]?.detail==true {
                        let v=m.view
                        Image(nsImage:im).resizable().frame(width:v.w*v.zoom/v.scale,height:v.h*v.zoom/v.scale)
                            .position(x:v.left+v.w*v.zoom/(2*v.scale)+1,y:v.top+v.h*v.zoom/(2*v.scale)+1)
                    }
                    if let pic=m.images[i],let plan=m.shown[i] {
                        let f=m.view.frame(plan)
                        Image(nsImage:pic).resizable().interpolation(m.view.zoom>1.5 && plan.detail ? .none:.high)
                            .frame(width:f.width,height:f.height).position(x:f.midX+1,y:f.midY+1)
                    }else if m.isUpdating{ProgressView().controlSize(.small)}
                    Gestures(m:m,i:i)
                }.frame(width:g.size.width,height:g.size.height).clipped()
            }
        }
            .clipShape(RoundedRectangle(cornerRadius:6))
            .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(selected ? blue:Color.white.opacity(0.08),lineWidth:selected ? 2:1).allowsHitTesting(false))
    }
}
struct Board:View {
    @ObservedObject var m:Studio
    @Environment(\.displayScale) var scale
    var body:some View{
        GeometryReader{g in
            let w=m.focus==nil ? (g.size.width-9)/2 : g.size.width
            let h=m.focus==nil ? (g.size.height-9)/2 : g.size.height
            let size=CGSize(width:w,height:h-34)
            ZStack(alignment:.topLeading) {
                ForEach(0..<4,id:\.self) { i in
                    if m.focus==nil || m.focus==i {
                        Cell(m:m,i:i).frame(width:w,height:h)
                            .offset(x:m.focus==nil && i%2==1 ? w+9:0,y:m.focus==nil && i>1 ? h+9:0)
                    }
                }
            }.frame(width:g.size.width,height:g.size.height,alignment:.topLeading)
                .onAppear{m.measure(size,scale);m.refresh()}.onChange(of:size){m.measure($0,scale)}.onChange(of:scale){m.measure(size,$0)}
        }.padding(10).background(base)
    }
}
struct Footer:View {
    @ObservedObject var m:Studio
    var body:some View{
        HStack(spacing:13){
            Text("输出").fontWeight(.medium)
            ForEach(0..<3,id:\.self){j in
                Toggle(names[j],isOn:Binding(get:{m.mask.contains(j)},set:{on in
                    var a=m.mask;if on{a.insert(j)}else{a.remove(j)};m.setMask(a)
                }))
            }
            Button(m.mask.count==3 ? "清空":"全选"){m.setMask(m.mask.count==3 ? []:[0,1,2])}.buttonStyle(.link)
            if m.photos.count>1 {
                Divider().frame(height:20)
                Toggle("单独指定",isOn:Binding(get:{m.overrides[m.index] != nil},set:{m.overrides[m.index]=$0 ? m.mask:nil}))
                    .help("勾选后，这一张独立选择输出 A、B、C。其余照片共用一组选项。")
            }
            Spacer(minLength:2)
            if m.photos.count>1{
                Picker("范围",selection:$m.batch){Text("当前照片").tag(false);Text("全部 \(m.photos.count) 张").tag(true)}.labelsHidden().pickerStyle(.segmented).frame(width:183)
            }
            Picker("格式",selection:$m.fmt){Text("JPEG").tag("jpeg");Text("TIFF 16 位").tag("tiff")}.labelsHidden().frame(width:105)
            Button("取消"){NSApp.keyWindow?.performClose(nil)}.controlSize(.large)
            Button("冲印 \(m.count) 张"){m.submit()}.buttonStyle(.borderedProminent).controlSize(.large).disabled(m.count==0)
        }.padding(.horizontal,18).frame(height:59).background(Color(white:0.155))
    }
}
struct CanvasView:View {
    @ObservedObject var m:Studio
    var body:some View{
        ZStack{
            VStack(spacing:0){
                Header(m:m)
                Divider()
                HStack(spacing:0){
                    VStack(spacing:0){
                        Board(m:m)
                        if !m.message.isEmpty {HStack { Text(m.message).lineLimit(3).textSelection(.enabled);Spacer();Button("重试"){m.refresh()}}.padding(10).background(Color.orange.opacity(0.16))}
                    }
                    Divider()
                    Inspector(m:m).frame(width:310)
                }
                Divider()
                Footer(m:m)
            }.disabled(m.busy || m.closed)
            if m.busy { Color.black.opacity(0.50);ProgressBox(m:m) }
        }.background(panel).preferredColorScheme(.dark)
            .sheet(isPresented:$m.preferences){ConfirmView(m:m)}
            .sheet(isPresented:$m.presentArticle){ArticleView(m:m)}
            .sheet(isPresented:$m.savePanel){SaveView(m:m)}
            .sheet(isPresented:$m.report){ReportView(m:m)}
    }
}
