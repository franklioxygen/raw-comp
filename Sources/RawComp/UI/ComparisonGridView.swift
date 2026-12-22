import SwiftUI

struct ComparisonGridView: View {
    var store: WorkspaceStore

    var body: some View {
        let panes = store.displayedPanes

        PaneGridLayout(columns: min(store.layout.columnCount, panes.count)) {
            ForEach(panes) { pane in
                ImagePaneView(store: store, pane: pane, showsSelection: panes.count > 1)
            }
        }
        .background(Color(nsColor: .separatorColor))
        .onGeometryChange(for: CGSize.self) { proxy in
            proxy.size
        } action: { size in
            store.updateComparisonCanvasSize(size)
        }
    }
}

/// Splits the available space evenly. The panes scroll themselves, so the grid must not.
private struct PaneGridLayout: Layout {
    let columns: Int
    private let gap: CGFloat = 1

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: CGSize(width: 800, height: 600))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard columns > 0, !subviews.isEmpty else {
            return
        }

        let rows = (subviews.count + columns - 1) / columns
        // Whole points keep every pane the same size and the gaps sharp.
        func edge(_ index: Int, of count: Int, length: CGFloat) -> CGFloat {
            ((length + gap) * CGFloat(index) / CGFloat(count)).rounded()
        }

        for (index, subview) in subviews.enumerated() {
            let column = index % columns
            let row = index / columns
            let left = edge(column, of: columns, length: bounds.width)
            let top = edge(row, of: rows, length: bounds.height)
            let size = CGSize(
                width: max(edge(column + 1, of: columns, length: bounds.width) - gap - left, 0),
                height: max(edge(row + 1, of: rows, length: bounds.height) - gap - top, 0)
            )
            subview.place(
                at: CGPoint(x: bounds.minX + left, y: bounds.minY + top),
                anchor: .topLeading,
                proposal: ProposedViewSize(size)
            )
        }
    }
}
