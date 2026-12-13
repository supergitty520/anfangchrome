import SwiftUI
import AppKit

// Trackpads deliver many deltas per gesture. Never change a roll after the finger lifts.
private final class WheelArea:NSView{
    var token:Any?, delta=0.0, last=0.0
    weak var model:Studio?
    override func hitTest(_ point:NSPoint)->NSView?{nil}
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        if let t=token{NSEvent.removeMonitor(t);token=nil}
        guard window != nil else{return}
        token=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel){[weak self] e in
            guard let s=self,let w=s.window,w==e.window,w.attachedSheet==nil,
                  s.bounds.contains(s.convert(e.locationInWindow,from:nil)),let m=s.model,!m.busy else{return e}
            if !e.momentumPhase.isEmpty{return nil}
            let dx=e.scrollingDeltaX,dy=e.scrollingDeltaY
            if e.phase == .began || e.timestamp-s.last>0.25 {s.delta=0}
            s.last=e.timestamp
            s.delta += abs(dx)>abs(dy) ? dx:dy
            if abs(s.delta)>=(e.hasPreciseScrollingDeltas ? 32:1){
                m.advance(s.delta<0 ? 1:-1);s.delta=0
            }
            return nil
        }
    }
    deinit{if let t=token{NSEvent.removeMonitor(t)}}
}
private struct Wheel:NSViewRepresentable{
    var m:Studio
    func makeNSView(context:Context)->WheelArea{let n=WheelArea();n.model=m;return n}
    func updateNSView(_ v:WheelArea,context:Context){v.model=m}
}
private struct Sleeve:View {
    var stock:Stock
    var brand:String{String(stock.name.split(separator:" ")[0])}
    var header:Color{
        switch brand{
        case "Kodak":return Color(red:1,green:0.76,blue:0.05)
        case "Fujifilm":return Color(red:0.02,green:0.49,blue:0.30)
        case "Agfa","Harman":return Color(red:0.78,green:0.13,blue:0.10)
        case "Ilford":return Color(white:0.91)
        case "Konica":return .blue
        default:return Color(white:0.24)
        }
    }
    var ink:Color{
        if stock.family=="bw"{return Color(white:0.09)}
        if stock.family=="slide"{return Color(red:0.06,green:0.24,blue:0.43)}
        if stock.family=="cine"{return Color(red:0.22,green:0.25,blue:0.31)}
        if stock.name.contains("Portra"){return Color(red:0.35,green:0.10,blue:0.34)}
        if stock.id=="G200"{return .orange}
        if stock.id=="EK10" || brand=="Agfa"{return Color(red:0.57,green:0.08,blue:0.05)}
        return Color(red:0.08,green:0.21,blue:0.19)
    }
    var body:some View{
        VStack(spacing:0){
            Text(brand).font(.system(size:13,weight:.black)).tracking(-0.45).minimumScaleFactor(0.55).lineLimit(1)
                .foregroundColor(brand=="Kodak" ? Color(red:0.78,green:0.1,blue:0.06):brand=="Ilford" ? .black:.white)
                .frame(width:72,height:28).background(header)
            Text(stock.name.dropFirst(brand.count+1).uppercased().replacingOccurrences(of:" ",with:"\n"))
                .font(.system(size:17,weight:.semibold)).lineLimit(4).minimumScaleFactor(0.43).multilineTextAlignment(.leading)
                .frame(width:61,height:59,alignment:.leading).frame(width:72).foregroundColor(.white).background(ink)
            HStack(spacing:2){
                ForEach(0..<10,id:\.self){i in Rectangle().frame(width:i%3==1 ? 2:1,height:6)}
                Spacer()
                Text(stock.id).font(.system(size:6,weight:.heavy)).lineLimit(1).minimumScaleFactor(0.67)
            }.foregroundColor(.black.opacity(0.78)).padding(.horizontal,5).frame(width:72,height:16).background(header)
        }.overlay(LinearGradient(colors:[.black.opacity(0.45),.white.opacity(0.16),.clear,.black.opacity(0.15)],startPoint:.leading,endPoint:.trailing).mask(HStack{Rectangle().frame(width:6);Spacer();Rectangle().frame(width:2)}))
            .clipShape(RoundedRectangle(cornerRadius:2.5))
            .overlay(RoundedRectangle(cornerRadius:2.5).strokeBorder(Color.white.opacity(0.28),lineWidth:1))
            .shadow(color:.black.opacity(0.75),radius:4,y:4)
    }
}
private struct Tile:Identifiable{
    let stock:Stock,d:Int
    var id:String{stock.id}
}
struct Shelf:View{
    @ObservedObject var m:Studio
    @Environment(\.accessibilityReduceMotion) var reduce
    let compact:Bool
    private func tiles(_ list:[Stock],_ i:Int)->[Tile]{
        if list.isEmpty{return []}
        return (-min(2,(list.count-1)/2)...min(2,list.count/2)).map{d in Tile(stock:list[(i+d+list.count)%list.count],d:d)}
    }
    var body:some View{
        let list=m.filtered
        let pos=list.firstIndex{$0.id==m.stock.id}
        let small=compact ? 0.70:1.0
        VStack(spacing:3){
            if list.isEmpty {
                Text("没有符合条件的胶卷").foregroundColor(.secondary)
                Button("查看全部胶卷"){m.query="";m.starOnly=false;m.family="all"}
            }else{
                HStack(spacing:0){
                    Tool("上一卷","chevron.left"){m.advance(-1)}.keyboardShortcut(.leftArrow,modifiers:[])
                    ZStack{
                        ForEach(tiles(list,pos ?? 0)){t in
                            let n=Double(abs(t.d))
                            Button{if t.stock.id==m.recipe.id {m.presentArticle=true} else {m.choose(t.stock.id)}}label:{
                                Sleeve(stock:t.stock)
                                    .brightness(t.d==0 && pos != nil ? 0:-0.15-n*0.08)
                                    .scaleEffect((1-n*0.099)*small)
                                    .rotation3DEffect(.degrees(t.d==0 ? 0:t.d>0 ? -44:44),axis:(x:0,y:1,z:0),perspective:0.50)
                            }.buttonStyle(.plain).accessibilityLabel(t.stock.name).help(m.link.library[t.id]!.summary)
                                .offset(x:Double(t.d)*(n==1 ? 54:46)*small,y:3*n)
                                .zIndex(3-n)
                        }
                    }.frame(maxWidth:.infinity).frame(height:compact ? 79:116)
                        .animation(reduce ? nil:.easeOut(duration:0.22),value:pos)
                        .overlay(Wheel(m:m).allowsHitTesting(false))
                        .simultaneousGesture(DragGesture(minimumDistance:10).onEnded{g in if abs(g.translation.width)>18 {m.advance(g.translation.width<0 ? 1:-1)}})
                    Tool("下一卷","chevron.right"){m.advance(1)}.keyboardShortcut(.rightArrow,modifiers:[])
                }
                Text(pos==nil ? "点选胶卷以应用":m.stock.name).fontWeight(.semibold).lineLimit(1).help(m.article.summary)
                HStack{
                    Slider(value:Binding(get:{Double(pos ?? 0)},set:{m.choose(list[min(list.count-1,max(0,Int($0.rounded())))].id)}),in:0...Double(max(1,list.count-1))).controlSize(.small).disabled(list.count==1).accessibilityLabel("浏览胶卷")
                    Text("\((pos ?? -1)+1) / \(list.count)").font(.caption).monospacedDigit().foregroundColor(.secondary)
                }.padding(.horizontal,23)
            }
        }.frame(maxWidth:.infinity).frame(height:compact ? 132:176)
            .background(LinearGradient(colors:[Color(white:0.07),Color(white:0.13),Color(white:0.065)],startPoint:.top,endPoint:.bottom)).cornerRadius(6).padding(7)
    }
}
