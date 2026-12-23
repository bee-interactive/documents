import AgentKit
import DocAgent

@main
enum Launcher {
    static func main() {
        if AgentProcess.isRequested() {
            AgentProcess.serve(DocumentTool.self)
        } else {
            Relaunch.lock.acquire()
            DocumentsApp.main()
        }
    }
}
