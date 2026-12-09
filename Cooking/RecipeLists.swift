import CookingCore
import SwiftUI

/// The ingredients, then the notes.
struct IngredientsList: View {
    let recipe: Recipe

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { i, ingredient in
                    if i > 0 { Divider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(ingredient.name)
                        Spacer(minLength: 8)
                        Text(ingredient.amount).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 11)
                }
                if !recipe.notes.isEmpty {
                    Text("NOTITIES")
                        .font(.footnote.weight(.bold))
                        .tracking(1)
                        .foregroundStyle(.secondary)
                        .padding(.top, 24)
                        .padding(.bottom, 8)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(recipe.notes, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 22)
        }
    }
}

/// Every step in order, the current one kept in view. Tapping one jumps there.
struct StepsList: View {
    let session: CookSession

    private var recipe: Recipe { session.recipe }

    var body: some View {
        let e = session.elapsed, ordered = recipe.orderedSteps
        let current = ordered.firstIndex { $0.phase(at: e) == .now }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(ordered.enumerated()), id: \.offset) { i, step in
                        row(step, phase: step.phase(at: e)).id(i)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 22)
            }
            .onAppear { if let current { proxy.scrollTo(current, anchor: .center) } }
            .onChange(of: current) { _, i in
                if let i { withAnimation { proxy.scrollTo(i, anchor: .center) } }
            }
        }
    }

    private func row(_ step: Step, phase: StepPhase) -> some View {
        let color = recipe.colors.color(step.kind.tone)
        return Button { session.seek(to: step.startSeconds) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(clock(step.startSeconds))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(color)
                    .frame(width: 44, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(step.title).font(.headline)
                    Text(step.detail.isEmpty ? recipe.laneName(of: step) : "\(recipe.laneName(of: step)) · \(step.detail)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(phase == .now ? recipe.colors.tint(step.kind.tone) : .clear, in: .rect(cornerRadius: 14))
            .overlay {
                if step.kind.isWarmUp && phase != .done {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(color.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                }
            }
            .opacity(phase == .done ? 0.45 : 1)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
