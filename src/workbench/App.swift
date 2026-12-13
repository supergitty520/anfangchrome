import SwiftUI
import AppKit

final class StudioDelegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var model:Studio!,window:NSWindow!
    var readyToQuit=false
    func applicationDidFinishLaunching(_ notification:Notification){
        let args=CommandLine.arguments
        do {
            guard args.count==3 else {throw Problem("请从 Lightroom Classic 的胶片冲印菜单打开。")}
            model=Studio(try Link(work:URL(fileURLWithPath:args[1]),root:URL(fileURLWithPath:args[2])))
        }catch{
            FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(2)
        }
        let menu=NSMenu()
        func item(_ title:String,_ entries:[(String,Selector,String)]) {
            let top=NSMenuItem();menu.addItem(top)
            let submenu=NSMenu(title:title);top.submenu=submenu
            for (name,act,key) in entries{submenu.addItem(withTitle:name,action:act,keyEquivalent:key)}
        }
        item("AnfangChrome",[("退出 AnfangChrome",#selector(NSApplication.terminate(_:)),"q")])
        item("文件",[("关闭选片台",#selector(NSWindow.performClose(_:)),"w")])
        item("编辑",[("撤销",Selector(("undo:")),"z"),("剪切",#selector(NSText.cut(_:)),"x"),("复制",#selector(NSText.copy(_:)),"c"),("粘贴",#selector(NSText.paste(_:)),"v"),("全选",#selector(NSText.selectAll(_:)),"a")])
        NSApp.mainMenu=menu
        let screen=NSScreen.screens.first{$0.frame.contains(NSEvent.mouseLocation)} ?? NSScreen.main!
        let f=screen.visibleFrame
        let rect=f.insetBy(dx:floor(f.width*0.012),dy:floor(f.height*0.017))
        window=NSWindow(contentRect:rect,styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="AnfangChrome 选片台";window.titleVisibility = .hidden
        window.titlebarAppearsTransparent=true;window.isMovableByWindowBackground=false
        window.minSize=NSSize(width:min(1010,rect.width),height:min(635,rect.height))
        window.isReleasedWhenClosed=false;window.delegate=self;window.appearance=NSAppearance(named:.darkAqua)
        window.contentView=NSHostingView(rootView:CanvasView(m:model).ignoresSafeArea())
        window.setFrame(rect,display:true)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    func windowShouldClose(_ sender:NSWindow)->Bool {NSApp.terminate(nil);return false}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        guard let m=model,!readyToQuit else{return .terminateNow}
        guard !m.busy,window.attachedSheet==nil,!m.closed else{NSSound.beep();return .terminateCancel}
        do{try m.persist()}catch{
            let a=NSAlert();a.messageText="设置保存失败";a.informativeText=error.localizedDescription
            a.addButton(withTitle:"返回");a.addButton(withTitle:"仍然关闭")
            if a.runModal() != .alertSecondButtonReturn{return .terminateCancel}
        }
        m.finish{self.readyToQuit=true;NSApp.reply(toApplicationShouldTerminate:true)}
        return .terminateLater
    }
}
@main struct Entry {
    @MainActor static func main(){
        let app=NSApplication.shared
        let delegate=StudioDelegate()
        app.setActivationPolicy(.regular)
        app.delegate=delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
