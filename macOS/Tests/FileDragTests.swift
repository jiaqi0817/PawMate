import AppKit

@main struct FileDragTests {
    static func main() {
        let desktop = FileDrag.Edges.desktop(icon: 64)
        precondition(desktop.left == 27 && desktop.right == 27)
        let bounds = CGRect(x:25,y:80,width:64,height:64)
        let atCenter = FileDrag.Edges.measured(bounds, cursor: CGPoint(x:57,y:112))
        precondition(atCenter == desktop)
        let atLeft = FileDrag.Edges.measured(bounds, cursor: CGPoint(x:38,y:116))!
        precondition(atLeft.left == 8 && atLeft.right == 46 && atLeft.lift == 4)
        precondition(atLeft.adjustment(angle:0,assist:1).x == 8)
        precondition(atLeft.adjustment(angle:.pi,assist:1).x == -46)
        precondition(atLeft.adjustment(angle:0,assist:0) == .zero)
        precondition(atLeft.adjustment(angle:.pi/2,assist:1).y > 27)
        precondition(FileDrag.Edges.measured(bounds, cursor: .zero) == nil)
        for width in [16,32,48,64,96,128] {
            let outline = FileDrag.Edges.desktop(icon:CGFloat(width))
            for side in [CGFloat(1),CGFloat(-1)] {
                for pet in [48,72,105,144] {
                    let x = outline.adjustment(angle: side>0 ? 0:.pi, assist:1).x
                    let distance = 0.445*CGFloat(pet)+x*side
                    let reach = distance - 0.445*CGFloat(pet)
                    precondition(abs(reach-CGFloat(width)/2+5)<0.01)
                }
            }
        }
        var state = FileDrag()
        state.begin(finder:false,iconSize:64)
        precondition(state.edges == FileDrag.Edges())
        state.begin(finder:true,iconSize:64)
        state.end()
        precondition(!state.active && state.edges == desktop)
        precondition(FileDrag.level.rawValue > CGWindowLevelForKey(.draggingWindow))
        precondition(FileDrag.level.rawValue < CGWindowLevelForKey(.cursorWindow))
        print("File drag: 6 icon sizes × 4 pet sizes, left/right, off-centre grab, layer and release passed")
    }
}
