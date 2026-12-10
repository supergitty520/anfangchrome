import AppKit
import SwiftUI

// zoom=1 means one source pixel per display pixel, including a Retina screen.
struct Viewport {
    var width=1050.0,height=700.0,scale=2.0
    var w=1200.0,h=800.0,x=0.5,y=0.5
    var manual:Double?
    var fit:Double {min(width/w,height/h,8)}
    var zoom:Double {manual ?? fit}
    var minZoom:Double {min(1,fit)}
    var left:Double {(width/2-x*w*zoom)/scale}
    var top:Double {(height/2-y*h*zoom)/scale}
    func center(_ t:Double,_ length:Double,_ viewport:Double)->Double {
        let span=min(0.5,viewport/(2*zoom*length))
        return min(1-span,max(span,t))
    }
    mutating func clamp(){
        if let z=manual {manual=min(8,max(minZoom,z))}
        x=center(x,w,width);y=center(y,h,height)
    }
    mutating func set(_ z:Double?,at pt:CGPoint=CGPoint(x:0.5,y:0.5)){
        let old=zoom
        manual=z.map{min(8,max(minZoom,$0))}
        let delta=1/old-1/zoom
        x+=(pt.x-0.5)*width*delta/w;y+=(pt.y-0.5)*height*delta/h
        clamp()
    }
    mutating func drag(from origin:CGPoint,by offset:CGSize){
        x=origin.x-offset.width*scale/(zoom*w);y=origin.y-offset.height*scale/(zoom*h);clamp()
    }
    func plan(index:Int,slots:[Recipe])->Plan{
        // Keep a whole proof for the overview. At higher magnification request an unscaled crop with an optical margin.
        let crop=zoom>=1 || (zoom>fit*1.05 && zoom>=0.48 && width*height/(zoom*zoom)<9_000_000)
        if !crop {
            let s=min(1,max(zoom,fit),3300/max(w,h))
            return Plan(index:index,slots:slots,detail:false,x:0.5,y:0.5,w:max(64,Int(ceil(w*s))),h:max(64,Int(ceil(h*s))))
        }
        let cw=max(64,min(8192,ceil(width/zoom))),ch=max(64,min(8192,ceil(height/zoom)))
        func position(_ center:Double,_ len:Double,_ size:Double)->Double{
            len<=size ? 0.5:min(1,max(0,(center*len-size/2)/(len-size)))
        }
        return Plan(index:index,slots:slots,detail:true,x:position(x,w,cw),y:position(y,h,ch),w:Int(cw),h:Int(ch))
    }
    func covers(_ previous:Plan, _ next:Plan)->Bool{
        guard previous.index==next.index else{return false}
        if previous.key==next.key{return true}
        guard previous.detail && next.detail else{return false}
        func rect(_ p:Plan)->CGRect{
            let cw=min(Double(p.w),w),ch=min(Double(p.h),h)
            return CGRect(x:round((w-cw)*p.x),y:round((h-ch)*(1-p.y)),width:cw,height:ch)
        }
        return rect(previous).contains(rect(next))
    }
    func frame(_ plan:Plan)->CGRect{
        let a=plan.detail ? min(Double(plan.w),w):w,b=plan.detail ? min(Double(plan.h),h):h
        let u=zoom/scale
        let dx=round((w-a)*plan.x),dy=h-b-round((h-b)*(1-plan.y))
        return CGRect(x:round((left+dx*u)*scale)/scale,y:round((top+dy*u)*scale)/scale,width:a*u,height:b*u)
    }
}
private final class HandView:NSView{
    weak var model:Studio?
    var start:NSPoint?,origin:CGPoint?
    var index=0
    var moved=false
    var lastTap:TimeInterval = -5
    var previousPoint=CGPoint.zero
    func point(_ e:NSEvent)->CGPoint{
        let p=convert(e.locationInWindow,from:nil)
        return CGPoint(x:p.x/max(bounds.width,1),y:1-p.y/max(bounds.height,1))
    }
    override func magnify(with event:NSEvent){
        model?.magnify(1+event.magnification,point(event),cell:index)
    }
    override func scrollWheel(with event:NSEvent){
        if !event.momentumPhase.isEmpty {return}
        let amount=event.scrollingDeltaY*(event.hasPreciseScrollingDeltas ? 0.009:0.17)
        if amount != 0 {model?.magnify(exp(min(0.6,max(-0.6,amount))),point(event),cell:index)}
    }
    override func mouseDown(with event:NSEvent){
        guard let m=model,!m.busy else{return}
        start=event.locationInWindow;origin=CGPoint(x:m.view.x,y:m.view.y);moved=false
        let t=event.locationInWindow
        let twice=event.timestamp-lastTap<NSEvent.doubleClickInterval && hypot(t.x-previousPoint.x,t.y-previousPoint.y)<4
        if event.clickCount==2 || twice {lastTap = -5;start=nil;m.toggleFocus(index)}
        else {previousPoint=t;lastTap=event.timestamp}
    }
    override func mouseDragged(with event:NSEvent){
        guard let m=model,let p=start,let o=origin,!m.busy else{return}
        let t=event.locationInWindow
        let offset=CGSize(width:t.x-p.x,height:p.y-t.y)
        if !moved && abs(offset.width)+abs(offset.height)<3{return}
        if !moved {NSCursor.closedHand.push();moved=true;lastTap = -5}
        m.view.drag(from:o,by:offset);m.viewportChanged(cell:index)
    }
    override func mouseUp(with event:NSEvent){
        defer{start=nil;origin=nil;moved=false}
        if moved {NSCursor.pop();model?.viewportChanged(cell:index)}
        else if start != nil && index>0 {model?.select(index-1)}
    }
}
struct Gestures:NSViewRepresentable {
    let m:Studio,i:Int
    func makeNSView(context:Context)->NSView{let v=HandView();v.model=m;v.index=i;return v}
    func updateNSView(_ nsView:NSView,context:Context){}
}
struct ZoomControls:View{
    @ObservedObject var m:Studio
    var body:some View{
        HStack(spacing:5){
            Button("适合窗口"){m.zoom(nil)}.foregroundColor(m.view.manual==nil ? blue:.primary)
            Tool("缩小","minus.magnifyingglass"){m.magnify(1/1.25)}.keyboardShortcut("-",modifiers:.command)
            Menu{
                ForEach([10,25,33,50,67,100,150,200,300,400,600,800],id:\.self){v in
                    Button("\(v)%"){m.zoom(Double(v)/100)}.disabled(Double(v)/100<m.view.minZoom)
                }
            }label:{Text(String(format:m.view.zoom<0.1 ? "%.1f%%":"%.0f%%",100*m.view.zoom)).monospacedDigit()}
            .frame(width:79).help("同步缩放比例，100% 时原图一个像素对应屏幕一个像素")
            Tool("放大","plus.magnifyingglass"){m.magnify(1.25)}.keyboardShortcut("=",modifiers:.command)
            Button("100%"){m.zoom(1)}.keyboardShortcut("1",modifiers:.command)
        }
    }
}

struct PixelRuler:View{
    let v:Viewport
    var body:some View{
        let n=[1,2,5,10,20,25,50,100,200,250,500,1000,2000,5000,10000].last{Double($0)*v.zoom/v.scale<=82} ?? 1
        let width=Double(n)*v.zoom/v.scale
        VStack(spacing:2){
            Text("\(n) px").monospacedDigit().font(.system(size:10,weight:.medium))
            Path{p in
                p.move(to:CGPoint(x:0,y:0));p.addLine(to:CGPoint(x:0,y:5))
                p.addLine(to:CGPoint(x:width,y:5));p.addLine(to:CGPoint(x:width,y:0))
                p.move(to:CGPoint(x:width/2,y:5));p.addLine(to:CGPoint(x:width/2,y:2))
            }.stroke(lineWidth:1).frame(width:width,height:6)
        }.foregroundColor(.secondary).frame(width:84)
         .help("横线长度对应原片上的 \(n) 个像素，四幅同步")
         .accessibilityElement(children:.ignore).accessibilityLabel("比例尺 \(n) 像素")
    }
}
