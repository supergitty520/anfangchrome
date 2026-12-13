import Foundation
import AppKit

let names = ["A","B","C"]
let familyNames = ["all":"全部类型","negative":"彩色负片","bw":"黑白胶卷","slide":"彩色反转片","cine":"电影胶片"]
let engineNames = ["matched":"实测优先","classic":"经典","spectral":"光谱 · 81 波段"]
let generic = ["negative":[("gloss","光面彩纸"),("matte","哑光彩纸")],"slide":[("lightbox","灯箱"),("projector","投影")],"bw":[("silver","中性银盐纸"),("fiber","暖调纤维纸")],"cine":[("cinema","电影正片"),("neutral","中性放映")]]
let fm = FileManager.default
struct Problem: LocalizedError {
    let title:String
    init(_ title:String){ self.title=title }
    var errorDescription:String? {title}
}
func split(_ text:String)->[String] { text.components(separatedBy:"\t").map{$0.removingPercentEncoding ?? $0} }
func join(_ a:[String])->String {
    a.map { $0.replacingOccurrences(of:"%",with:"%25").replacingOccurrences(of:"\t",with:"%09").replacingOccurrences(of:"\n",with:"%0A").replacingOccurrences(of:"\r",with:"%0D") }.joined(separator:"\t")
}
struct Paper:Identifiable { let id:String;let name:String;let direct:[Int] }
struct Stock:Identifiable {
    let id:String, name:String, family:String, paper:String
    let grain:Int, halo:Int
    var media:[Paper]=[]
    func defaults(engine:String="matched")->Recipe {Recipe(id:id,paper:paper,push:0,grain:grain,halo:halo,engine:engine)}
    func papers(_ e:String)->[Paper] {
        let list=generic[family] ?? []
        let fallback=list.filter{ e != "matched" || $0.0 != paper }.map{Paper(id:$0.0,name:(e=="matched" ? "模拟 · " : "")+$0.1,direct:[])}
        return (e=="matched" ? media:[])+fallback
    }
}
struct Recipe:Codable,Hashable {
    var id:String,paper:String,push:Int,grain:Int,halo:Int,engine:String
    var args:[String] { [id,paper,String(push),String(grain),String(halo),engine] }
}
struct Saved:Codable {
    var slots:[Recipe]
    var active:Int=0
    var groups:[String:[Recipe]]=[:]
}
struct Input {
    let file:String,seed:String,width:Int,height:Int,folder:String
}
struct Job {
    let image:Int,slot:Int,recipe:Recipe,format:String,destination:String,stack:Bool
    var code:[String] { ["print",String(image+1),format,names[slot]] + recipe.args + [destination,stack ? "yes":"no"] }
}
struct Article:Codable {
    let iso:String,process:String,summary:String,history:String,look:String,usage:String,people:String,proof:String
    let sources:[String]
}
struct Plan {
    let index:Int,slots:[Recipe],detail:Bool,x:Double,y:Double,w:Int,h:Int
    var key:String { [String(index),detail ? "detail":"fit",String(detail ? x:0.5),String(detail ? y:0.5),String(w),String(h)].joined(separator:"/") }
}
// Full-chroma JPEG proofs vary substantially in size. Limit their retained
// compressed bytes as well as count, independently of the visible pictures.
struct ProofCache {
    private var images=[Recipe:Data]()
    private var order=[Recipe]()
    private(set) var bytes=0
    let limit:Int
    init(limit:Int=64*1024*1024){self.limit=limit}
    mutating func removeAll(){images.removeAll();order.removeAll();bytes=0}
    mutating func get(_ recipe:Recipe)->Data?{
        guard let data=images[recipe] else{return nil}
        order.removeAll{$0==recipe}
        order.append(recipe)
        return data
    }
    mutating func insert(_ data:Data,for recipe:Recipe){
        if let old=images.removeValue(forKey:recipe){
            bytes-=old.count;order.removeAll{$0==recipe}
        }
        guard data.count<=limit else{return}
        while order.count>=12 || bytes+data.count>limit {
            let oldest=order.removeFirst()
            bytes-=images.removeValue(forKey:oldest)!.count
        }
        images[recipe]=data;order.append(recipe);bytes+=data.count
    }
}
final class Link {
    let work:URL,root:URL,stocks:[Stock],lookup:[String:Stock],photos:[Input]
    let library:[String:Article]
    var initial:Saved
    var directory:String,format:String
    var stars=Set<String>(),presets=[String:Recipe]()
    init(work:URL,root:URL)throws{
        self.work=work; self.root=root
        func rows(_ p:URL)throws->[[String]] {try String(contentsOf:p,encoding:.utf8).split(separator:"\n").map{split(String($0))}}
        var db=[String:Stock]()
        for r in try rows(root.appendingPathComponent("Stocks.tsv")).dropFirst(){
            guard r.count==13,let g=Int(r[8]),let h=Int(r[9]) else {throw Problem("胶卷索引不完整")}
            db[r[0]]=Stock(id:r[0],name:r[1],family:r[2],paper:r[10],grain:g,halo:h)
        }
        for r in try rows(root.appendingPathComponent("Process.tsv")){
            guard r.count==5,let st=db[r[0]] else {throw Problem("相纸索引不完整")}
            let paper=Paper(id:r[3]=="1" ? st.paper:"fp_"+r[1],name:r[2],direct:r[4].split(separator:",").compactMap{Int($0)})
            if r[3]=="1" {db[r[0]]?.media.insert(paper,at:0)} else {db[r[0]]?.media.append(paper)}
        }
        guard db.count==12,db.values.allSatisfy({$0.media.first?.id==$0.paper}) else {throw Problem("请重新安装完整的 AnfangChrome")}
        lookup=db; stocks=db.values.sorted{$0.name.localizedStandardCompare($1.name) == .orderedAscending}
        library=try JSONDecoder().decode([String:Article].self,from:Data(contentsOf:root.appendingPathComponent("Films.json")))
        guard Set(library.keys)==Set(db.keys) else {throw Problem("胶片档案与胶卷索引不符")}
        let items=try rows(work.appendingPathComponent("manifest"))
        guard let header=items.first,header.count==5 else {throw Problem("没有收到 Lightroom 的选择")}
        directory=header[1];format=header[2]=="tiff" ? "tiff":"jpeg"
        var inputs=[Input]()
        func valid(_ r:Recipe)->Bool {
            db[r.id]?.papers(r.engine).contains(where:{$0.id==r.paper})==true && engineNames[r.engine] != nil && abs(Double(r.push))<=3 && (0...100).contains(r.grain) && (0...100).contains(r.halo)
        }
        for r in items.dropFirst(){
            if r[0]=="photo",r.count==6 {inputs.append(Input(file:r[1],seed:r[2],width:Int(r[3]) ?? 0,height:Int(r[4]) ?? 0,folder:r[5]))}
            if r[0]=="star",r.count==2,db[r[1]] != nil {stars.insert(r[1])}
            if r[0]=="preset",r.count==8 {
                let p=Recipe(id:r[2],paper:r[3],push:Int(r[4]) ?? 0,grain:Int(r[5]) ?? 0,halo:Int(r[6]) ?? 0,engine:r[7])
                if valid(p){presets[r[1]]=p}
            }
        }
        guard !inputs.isEmpty else {throw Problem("没有可冲印的照片")}
        photos=inputs
        var saved=Saved(slots:["P400","G200","X400"].map{db[$0]!.defaults()})
        if let data=try? Data(contentsOf:work.appendingPathComponent("session.json")),let prior=try? JSONDecoder().decode(Saved.self,from:data),
           prior.slots.count==3,(0..<3).contains(prior.active) {
            for (index, recipe) in prior.slots.enumerated() where valid(recipe) {
                saved.slots[index]=recipe
            }
            saved.active=prior.active
            saved.groups=prior.groups.filter{$0.value.count==3 && $0.value.allSatisfy(valid)}
        }
        initial=saved
    }
    func save(_ saved:Saved,stars:Set<String>,presets:[String:Recipe],dir:String,fmt:String)throws{
        var rows=[join(["options",saved.slots[saved.active].id,fmt,saved.slots[saved.active].engine,dir])]
        rows += stars.sorted().map{join(["star",$0])}
        rows += presets.keys.sorted().map{join(["preset",$0]+presets[$0]!.args)}
        try JSONEncoder().encode(saved).write(to:work.appendingPathComponent("updated.json"),options:.atomic)
        try rows.joined(separator:"\n").write(to:work.appendingPathComponent("prefs"),atomically:true,encoding:.utf8)
    }
    // The queue is serial. Only the host has the selection, the source paths, and catalog access.
    func send(_ fields:[String])throws->String {
        if fields.first=="print" {masterIndex=nil;masterPath=nil;lastKey="";cache.removeAll()}
        let reply=work.appendingPathComponent("response")
        try join(fields).write(to:work.appendingPathComponent("request"),atomically:true,encoding:.utf8)
        while !fm.fileExists(atPath:reply.path) {
            if !fm.fileExists(atPath:work.path) || getppid()==1 { throw Problem("Lightroom 会话已结束") }
            Thread.sleep(forTimeInterval:0.045)
        }
        let r=split(try String(contentsOf:reply,encoding:.utf8))
        try fm.removeItem(at:reply)
        guard r.count==2, r[0]=="ok" else {throw Problem(r.last ?? "Lightroom 没有响应")}
        return r[1]
    }
    func run(_ args:[String])throws {
        let p=Process(),err=Pipe()
        p.executableURL=root.appendingPathComponent("film-render");p.arguments=args;p.standardError=err
        try p.run()
        let bytes=err.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        if p.terminationStatus != 0 {throw Problem("冲印程序异常。"+String(decoding:bytes.prefix(360),as:UTF8.self))}
    }
    private var masterIndex:Int?, masterPath:String?
    var lastSize:CGSize?
    private var lastKey="",cache=ProofCache()
    func previews(_ plan:Plan,cells:[Int],current:()->Bool,more:()->Bool,dimensions:(CGSize)->Void,show:(Int,Data)->Void)throws{
        let base=work.appendingPathComponent("common.tif"),before=work.appendingPathComponent("original.jpg")
        func clear(_ url:URL)throws{if fm.fileExists(atPath:url.path){try fm.removeItem(at:url)}}
        if plan.key != lastKey {
            let src:String
            if masterIndex==plan.index,let path=masterPath,fm.fileExists(atPath:path) {
                src=path
            } else {
                masterIndex=nil;masterPath=nil
                src=try send(["master",String(plan.index+1)])
                masterIndex=plan.index;masterPath=src
            }
            if !current(){return}
            if let container=CGImageSourceCreateWithURL(URL(fileURLWithPath:src) as CFURL,nil),
               let info=CGImageSourceCopyPropertiesAtIndex(container,0,nil) as? [CFString:Any],
               let w=info[kCGImagePropertyPixelWidth] as? Int,let h=info[kCGImagePropertyPixelHeight] as? Int {
                lastSize=CGSize(width:w,height:h)
            }
            lastKey="";cache.removeAll()
            try clear(base);try clear(before)
            try run(["prepare",src,base.path,before.path,plan.detail ? "detail":"fit",String(plan.x),String(plan.y),String(plan.w),String(plan.h)])
            lastKey=plan.key
        }
        guard current() else{return}
        if let size=lastSize {dimensions(size)}
        for (position,cell) in cells.enumerated(){
            guard current(),position==0 || more() else{return}
            if cell==0 {show(0,try Data(contentsOf:before));continue}
            let i=cell-1,r=plan.slots[i]
            if let hit=cache.get(r){show(i+1,hit);continue}
            let dst=work.appendingPathComponent("preview-\(i).jpg")
            try clear(dst)
            try run(["render",base.path,dst.path,root.appendingPathComponent("Stocks.tsv").path]+Array(r.args.prefix(5))+[photos[plan.index].seed,"proof","jpeg",r.engine])
            let data=try Data(contentsOf:dst)
            cache.insert(data,for:r)
            show(i+1,data)
        }
    }
}

