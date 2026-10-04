//
//  DocumentRow.swift
//  OfficeFlow
//

import SwiftUI
import SwiftData

struct DocumentRow: View {
    @Environment(\.modelContext) private var modelContext
    let document: OfficeDocument

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: document.category.icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(document.category.color)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(document.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(document.category.rawValue)
                    Text("•")
                    Text(document.updatedAt, style: .date)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 5) {
                Text(document.status.rawValue)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(document.status.color.opacity(0.15)))
                    .foregroundStyle(document.status.color)

                if let due = document.dueDate, document.status != .archiviert {
                    HStack(spacing: 3) {
                        Image(systemName: "clock")
                        Text(due, style: .date)
                    }
                    .font(.caption2)
                    .foregroundStyle(document.isOverdue ? Color.red : Color.secondary)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(Color(.secondarySystemGroupedBackground))
        )
        .contentShape(Rectangle())
        .contextMenu {
            Button(role: .destructive) {
                modelContext.delete(document)
                try? modelContext.save()
            } label: {
                Label("Löschen", systemImage: "trash")
            }
        }
    }
}
