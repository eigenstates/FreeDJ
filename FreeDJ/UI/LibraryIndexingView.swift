import SwiftUI

struct LibraryIndexingView: View {
    @ObservedObject var indexer: AudioLibraryIndexer
    var onComplete: ([IndexedAudioFile]) -> Void
    
    var body: some View {
        VStack(spacing: 20) {
            Text("Indexing Music Library")
                .font(.headline)
            
            VStack(spacing: 12) {
                ProgressView(value: indexer.progress)
                    .tint(.cyan)
                
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current File")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text(indexer.currentFile.isEmpty ? "Starting..." : indexer.currentFile)
                            .font(.caption2)
                            .lineLimit(2)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("Progress")
                            .font(.caption)
                            .foregroundStyle(.gray)
                        Text("\(indexer.indexedFiles)/\(indexer.totalFiles)")
                            .font(.caption2)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(white: 0.08))
                .cornerRadius(6)
            }
            
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass.circle")
                    .foregroundStyle(.cyan)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Building Index")
                        .font(.caption)
                        .fontWeight(.medium)
                    Text("BPM and duration will be analyzed")
                        .font(.caption2)
                        .foregroundStyle(.gray)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(white: 0.05))
            .cornerRadius(6)
            
            Spacer()
        }
        .padding(24)
        .frame(minHeight: 280)
        .frame(maxWidth: .infinity)
        .background(Color(white: 0.04))
        .cornerRadius(12)
        .onChange(of: indexer.isIndexing) { oldValue, newValue in
            if !newValue && oldValue {
                // Indexing complete - onComplete will be called by the parent
            }
        }
    }
}

#Preview {
    LibraryIndexingView(indexer: AudioLibraryIndexer()) { _ in }
}
