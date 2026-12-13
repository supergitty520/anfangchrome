import AppKit
import SwiftUI

final class Studio:ObservableObject {
    let link:Link
    @Published var saved:Saved
    @Published var stars:Set<String>
    @Published var presets:[String:Recipe]
    @Published var dir:String
    @Published var fmt:String
    @Published var index=0
    @Published var view=Viewport()
    @Published var shown=[Int:Plan]()
    @Published var overview=[Int:NSImage]()
    var trueSizes=[Int:CGSize]()
    @Published var focus:Int?=nil
    @Published var family="all"
    @Published var search=false
    @Published var query=""
    @Published var starOnly=false
    @Published var outputs:Set<Int>=[0]
    @Published var overrides=[Int:Set<Int>]()
    @Published var batch=false
    @Published var stack=false
    @Published var images:[NSImage?]=Array(repeating:nil,count:4)
    @Published var message=""
    @Published var isUpdating=false
    @Published var busy=false
    @Published var cancelling=false
    @Published var completed=0
    @Published var total=0
    @Published var failures=[(Job,String)]()
    @Published var queued=[Job]()
    @Published var report=false
    @Published var presentArticle=false
    @Published var preferences=false
    @Published var savePanel=false
    @Published var presetName=""
    @Published var asSet=false
    @Published var progressText=""
    @Published var batchTitle=""
    var closed=false
    private let queue=DispatchQueue(label:"com.suxi.anfangchrome.session",qos:.userInitiated)
    private var revision=0
    private let lock=NSLock()
    private var stop=false
    private var debounce:DispatchWorkItem?
    private var lastPlan:Plan?
    private var previewRunning=false
    private var motion=0
    private var preferredCell=1
    var photos:[Input]{ link.photos }
    var active:Int { saved.active }
    var recipe:Recipe {saved.slots[active]}
    var stock:Stock {link.lookup[recipe.id]!}
    var article:Article {link.library[recipe.id]!}
    var filtered:[Stock] {
        link.stocks.filter{(family=="all" || $0.family==family) && (!starOnly || stars.contains($0.id)) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.id.localizedCaseInsensitiveContains(query))}
    }
    var mask:Set<Int> {overrides[index] ?? outputs}
    var count:Int {
        if !batch {return mask.count}
        return photos.indices.reduce(0){$0+(overrides[$1] ?? outputs).count}
    }
    var meters:String {
        let p=recipe
        guard p.engine=="matched" else{return engineNames[p.engine] ?? ""}
        if abs(p.push)>2 {return "超出实测档位，按模型外推"}
        guard let m=stock.media.first(where:{$0.id==p.paper}) else{return "模拟介质 · 模型推算"}
        return m.direct.contains(p.push) ? "同卷同档实测":"参考同类实测推算"
    }
    init(_ link:Link){
        self.link=link;saved=link.initial;stars=link.stars;presets=link.presets;dir=link.directory;fmt=link.format
        outputs=[link.initial.active];sizeForPhoto()
    }
    func persist()throws{try link.save(saved,stars:stars,presets:presets,dir:dir,fmt:fmt)}
    func saveNow(){do{try persist()}catch{message="设置未能保存。"+error.localizedDescription}}
    func select(_ i:Int){saved.active=i;if focus != nil{focus=i+1};clearFiltersIfNeeded()}
    func clearFiltersIfNeeded(){
        if !filtered.contains(where:{$0.id==stock.id}) {family="all";starOnly=false;query=""}
    }
    func reset(){saved.slots[active]=stock.defaults(engine:recipe.engine);refresh()}
    func choose(_ id:String){
        guard let film=link.lookup[id],id != recipe.id else{return}
        saved.slots[active]=film.defaults(engine:recipe.engine);refresh()
    }
    func advance(_ step:Int){
        let list=filtered
        guard !list.isEmpty else{return}
        let origin=list.firstIndex{$0.id==recipe.id} ?? (step>0 ? -1:0)
        choose(list[(origin+step+list.count*10)%list.count].id)
    }
    func toggleStar(){let k=recipe.id;if !stars.insert(k).inserted{stars.remove(k)};saveNow()}
    func change<T>(_ key:WritableKeyPath<Recipe,T>,_ value:T){saved.slots[active][keyPath:key]=value;refresh()}
    func engine(_ id:String){
        let old=recipe
        var next=old;next.engine=id
        if !stock.papers(id).contains(where:{$0.id==old.paper}){next.paper=stock.paper}
        saved.slots[active]=next;refresh()
    }
    func copy(to i:Int){saved.slots[i]=recipe;refresh()}
    func load(_ name:String,group:Bool){
        if group,let value=saved.groups[name]{saved.slots=value}
        else if !group,let value=presets[name]{saved.slots[active]=value}
        clearFiltersIfNeeded();refresh()
    }
    func store(){
        let n=presetName.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !n.isEmpty else{return}
        if asSet {saved.groups[n]=saved.slots} else {presets[n]=recipe}
        savePanel=false;saveNow()
    }
    func setMask(_ new:Set<Int>){
        if overrides[index] != nil {overrides[index]=new} else {outputs=new}
    }
    func go(_ target:Int){
        guard !busy,photos.indices.contains(target),target != index else{return}
        index=target;sizeForPhoto();refresh()
    }
    func sizeForPhoto(){
        let p=photos[index]
        let size=trueSizes[index] ?? CGSize(width:p.width,height:p.height)
        view.w=size.width>0 ? size.width:1200;view.h=size.height>0 ? size.height:800
        view.clamp()
    }
    func measure(_ size:CGSize,_ scale:CGFloat){
        let w=max(64,(size.width-2)*scale),h=max(64,(size.height-2)*scale)
        if view.width != w || view.height != h || view.scale != scale {
            view.scale=scale;view.width=w;view.height=h;view.clamp();refresh()
        }
    }
    func magnify(_ amount:Double,_ point:CGPoint=CGPoint(x:0.5,y:0.5),cell:Int?=nil){
        guard !busy,!closed else{return}
        let next=min(8,max(view.minZoom,view.zoom*amount))
        guard next != view.zoom else{return}
        view.set(next,at:point);viewportChanged(cell:cell ?? focus ?? active+1)
    }
    func zoom(_ value:Double?){view.set(value);viewportChanged(cell:focus ?? active+1)}
    func toggleFocus(_ i:Int){if i>0{saved.active=i-1;clearFiltersIfNeeded()};focus=focus==nil ? i:nil}
    private func invalidate()->Int {
        debounce?.cancel();previewRunning=false;lock.lock();defer{lock.unlock()}
        revision+=1;return revision
    }
    private func valid(_ r:Int)->Bool{lock.lock();defer{lock.unlock()};return r==revision}
    // Gesture updates keep the in-flight preferred cell. Intermediate viewports are coalesced.
    func viewportChanged(cell:Int){
        guard !busy,!closed else{return}
        preferredCell=cell
        lock.lock();motion+=1;lock.unlock()
        if !previewRunning {schedulePreview(delay:0)}
    }
    private func sameMotion(_ value:Int)->Bool{
        lock.lock();defer{lock.unlock()};return motion==value
    }
    func refresh(delay:Double=0.13){
        guard !busy,!closed else{return}
        _=invalidate();preferredCell=focus ?? active+1;schedulePreview(delay:delay)
    }
    private func schedulePreview(delay:Double){
        let ticket=revision,serial=motion
        let plan=view.plan(index:index,slots:saved.slots)
        if lastPlan?.index != index {images=Array(repeating:nil,count:4);shown.removeAll();overview.removeAll()}
        else if let old=lastPlan {for i in 0..<3 where old.slots[i] != plan.slots[i] {overview[i+1]=nil}}
        lastPlan=plan
        let order=[preferredCell]+(0..<4).filter{$0 != preferredCell}
        let cells=order.filter{i in
            guard let old=shown[i],view.covers(old,plan) else{return true}
            return i>0 && old.slots[i-1] != plan.slots[i-1]
        }
        guard !cells.isEmpty else{isUpdating=false;return}
        message="";isUpdating=true;previewRunning=true
        let work=DispatchWorkItem{[weak self] in
            guard let m=self,m.valid(ticket) else{return}
            var problem=""
            do{
                try m.link.previews(plan,cells:cells,current:{m.valid(ticket)},more:{m.sameMotion(serial)},dimensions:{size in
                    DispatchQueue.main.async{
                        guard m.valid(ticket),m.index==plan.index else{return}
                        m.trueSizes[plan.index]=size
                        if size.width != m.view.w || size.height != m.view.h {m.sizeForPhoto();m.refresh(delay:0)}
                    }
                }) {i,data in
                    DispatchQueue.main.async {
                        guard m.valid(ticket) else{return}
                        if let im=NSImage(data:data){m.images[i]=im;m.shown[i]=plan;if !plan.detail{m.overview[i]=im}}
                        else{m.message="预览图无法解码，请重试。"}
                    }
                }
            }catch{problem=error.localizedDescription}
            let text=problem
            DispatchQueue.main.async {
                guard m.valid(ticket) else{return}
                m.previewRunning=false
                if !m.sameMotion(serial){m.schedulePreview(delay:0);return}
                if !text.isEmpty {m.message=text}
                m.isUpdating=false
            }
        }
        debounce=work;queue.asyncAfter(deadline:.now()+delay,execute:work)
    }
    func pickFolder(){
        let p=NSOpenPanel();p.canChooseFiles=false;p.canChooseDirectories=true;p.canCreateDirectories=true
        p.allowsMultipleSelection=false;p.directoryURL=URL(fileURLWithPath:dir);p.prompt="使用此文件夹"
        if p.runModal() == .OK,let folder=p.url {dir=folder.path;stack=false}
    }
    var relevant:[Int]{batch ? Array(photos.indices):[index]}
    var stackAllowed:Bool {relevant.filter{!(overrides[$0] ?? outputs).isEmpty}.allSatisfy{ photos[$0].folder==dir }}
    var estimate:String{
        var n:Int64=0
        for i in relevant{
            let p=photos[i]
            let c=(overrides[i] ?? outputs).count
            if c==0{continue}
            if p.width<=0 || p.height<=0{return "体积待 Lightroom 读取尺寸后确定"}
            n+=Int64(p.width)*Int64(p.height)*Int64(c)
        }
        let size=ByteCountFormatter.string(fromByteCount:n*(fmt=="jpeg" ? 1:8),countStyle:.file)
        return fmt=="jpeg" ? "约 "+size+"，随内容变化":"未压缩约 "+size
    }
    func submit(){
        guard count>0,!busy else{return}
        var jobs=[Job]()
        for i in relevant {
            for j in (overrides[i] ?? outputs).sorted(){
                jobs.append(Job(image:i,slot:j,recipe:saved.slots[j],format:fmt,destination:dir,stack:stack && stackAllowed))
            }
        }
        queued=jobs;preferences=true
    }
    func runJobs(_ jobs:[Job]){
        guard !busy,!jobs.isEmpty else{return}
        _=invalidate();isUpdating=false;report=false;preferences=false;saveNow()
        busy=true;completed=0;total=jobs.count;failures=[];queued=[];cancelling=false;progressText="正在准备照片…"
        lock.lock();stop=false;lock.unlock()
        queue.async { [self] in
            var todo=jobs[...],bad=[(Job,String)](),ok=0
            while let j=todo.first {
                lock.lock();let abort=stop;lock.unlock()
                if abort {break}
                todo=todo.dropFirst()
                DispatchQueue.main.async{self.progressText=self.photos[j.image].file+"  ·  "+names[j.slot]+"  ·  "+self.link.lookup[j.recipe.id]!.name}
                do{_ = try link.send(j.code);ok+=1}
                catch{bad.append((j,error.localizedDescription))}
                DispatchQueue.main.async{self.completed+=1}
            }
            let pending=Array(todo),failed=bad,success=ok
            DispatchQueue.main.async{
                self.busy=false;self.cancelling=false;self.failures=failed;self.queued=pending
                self.batchTitle="已回库 \(success) 张"+(failed.isEmpty ? "":"，失败 \(failed.count) 张")+(pending.isEmpty ? "":"，未处理 \(pending.count) 张")
                self.report=true;self.refresh(delay:0)
            }
        }
    }
    func cancel(){lock.lock();stop=true;lock.unlock();cancelling=true}
    func finish(_ then:@escaping ()->Void){
        if closed{return}
        closed=true;_=invalidate()
        queue.async{DispatchQueue.main.async{then()}}
    }
}

