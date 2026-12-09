import BethCore
import SwiftUI

struct TaskSortMenu: View {
    @Bindable var settings: TaskSettings

    var body: some View {
        Menu {
            Picker("Sort by", selection: $settings.sort) {
                ForEach(TaskSort.allCases, id: \.self) { sort in
                    Text(sort.title).tag(sort)
                }
            }
            .pickerStyle(.inline)
            Toggle("Reverse order", isOn: $settings.isSortReversed)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .tooltip("Sort tasks")
        .accessibilityLabel("Sort tasks")
    }
}

struct TaskFilterMenu: View {
    @Binding var filter: TaskFilter
    let items: [WorkItem]
    let rules: [LabelRule]

    var body: some View {
        Menu {
            Menu("Connection") {
                ForEach(TaskSource.allCases.filter { source in items.contains { $0.source == source } }, id: \.self) { source in
                    toggle(source.displayName, value: source, in: \.sources)
                }
            }
            Menu("Project") {
                ForEach(TaskFilter.projects(in: items), id: \.self) { project in
                    toggle(project, value: project, in: \.projects)
                }
            }
            Menu("Label") {
                ForEach(rules) { rule in
                    toggle(rule.name, value: TaskLabelChoice.rule(rule.id), in: \.labels)
                }
                Divider()
                ForEach(TaskFilter.unmappedLabels(in: items, rules: rules), id: \.self) { label in
                    toggle(label, value: TaskLabelChoice.label(label), in: \.labels)
                }
            }
            Divider()
            Button("Clear filters") { filter = TaskFilter() }
                .disabled(filter.isEmpty)
        } label: {
            Image(systemName: filter.isEmpty ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .menuIndicator(.hidden)
        .fixedSize()
        .tooltip("Filter tasks")
        .accessibilityLabel(filter.isEmpty ? "Filter tasks" : "Filter tasks, filters are on")
    }

    private func toggle<Value: Hashable>(_ title: String, value: Value, in keyPath: WritableKeyPath<TaskFilter, Set<Value>>) -> some View {
        Toggle(
            isOn: Binding(
                get: { filter[keyPath: keyPath].contains(value) },
                set: { isOn in
                    if isOn {
                        filter[keyPath: keyPath].insert(value)
                    } else {
                        filter[keyPath: keyPath].remove(value)
                    }
                })
        ) {
            Text(verbatim: ControlCharacterSanitizer.singleLine(title))
        }
    }
}
