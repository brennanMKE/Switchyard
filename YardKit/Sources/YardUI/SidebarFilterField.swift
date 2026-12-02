// SidebarFilterField.swift
//
// #0653: the sidebar's ref filter (#0378) as a search field at the top of
// the sidebar. `.searchable(placement: .sidebar)` only lands in the sidebar
// of a `NavigationSplitView`; `ContentView` is an `HSplitView`, so it put
// the field in the window toolbar, where AppKit collapsed it to a 39-pt
// Search button whenever the toolbar was full (the M10 milestone-end VM
// run). An `NSSearchField` here is always expanded and is still a
// SearchField with the "Filter" placeholder to accessibility, which is how
// the VM spikes find it (`sidebarFilterField()`).

import AppKit
import SwiftUI

struct SidebarFilterField: NSViewRepresentable {
    @Binding var text: String
    let prompt: String

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = prompt
        field.stringValue = text
        // Every keystroke and the clear button send the action.
        field.sendsSearchStringImmediately = true
        field.target = context.coordinator
        field.action = #selector(Coordinator.searchFieldChanged(_:))
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        // Reads only: the binding is written from the field's action, an
        // event, never from here.
        context.coordinator.text = $text
        if field.stringValue != text {
            field.stringValue = text
        }
    }

    final class Coordinator: NSObject {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        /// The field's action: copies what it holds into the binding.
        @objc func searchFieldChanged(_ sender: NSSearchField) {
            if text.wrappedValue != sender.stringValue {
                text.wrappedValue = sender.stringValue
            }
        }
    }
}
