import SwiftUI

/// The annoying part. Custom keypad (no pasting), 30s per problem,
/// wrong answers add 2 more problems, leaving the app restarts the test.
struct MathTestView: View {
    let startingCount: Int
    let onPass: (Int) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var total: Int
    @State private var solved = 0
    @State private var problem = MathProblem.random()
    @State private var answer = ""
    @State private var secondsLeft = MathTestView.secondsPerProblem
    @State private var message: String?
    @State private var shake: CGFloat = 0
    @State private var finished = false

    static let secondsPerProblem = 30
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(startingCount: Int, onPass: @escaping (Int) -> Void) {
        self.startingCount = startingCount
        self.onPass = onPass
        _total = State(initialValue: startingCount)
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Ok fine. But first, math.")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                Text("\(solved) of \(total) solved · no calculator")
                    .font(.subheadline.monospacedDigit())
                    .foregroundColor(.secondary)
                ProgressView(value: Double(solved), total: Double(max(total, 1)))
                    .tint(Theme.amber)
            }

            Spacer(minLength: 0)

            Text(problem.text)
                .font(.system(size: 44, weight: .bold, design: .rounded).monospacedDigit())
                .modifier(Shake(amount: shake))

            Text(answer.isEmpty ? " " : answer)
                .font(.system(size: 40, weight: .semibold, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 64)
                .background(Theme.card)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            HStack {
                Text(message ?? " ").foregroundColor(.red)
                Spacer()
                Text("\(secondsLeft)s")
                    .monospacedDigit()
                    .foregroundColor(secondsLeft <= 5 ? .red : .secondary)
            }
            .font(.subheadline)

            Spacer(minLength: 0)

            keypad
        }
        .onReceive(timer) { _ in
            guard !finished else { return }
            secondsLeft -= 1
            if secondsLeft <= 0 { penalize("Too slow. +1 problem.", extra: 1) }
        }
        .onChange(of: scenePhase) { phase in
            // Left to use a calculator? Start over.
            if phase != .active && !finished {
                solved = 0
                total = startingCount
                message = "You left the app. Starting over."
                nextProblem()
            }
        }
    }

    private var keypad: some View {
        let keys = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "−", "0", "⌫"]
        return VStack(spacing: 10) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(keys, id: \.self) { key in
                    Button { tap(key) } label: {
                        Text(key)
                            .font(.title2.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Theme.card)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .foregroundColor(.white)
                }
            }
            Button("Submit", action: submit)
                .buttonStyle(BigButtonStyle())
                .disabled(answer.isEmpty || answer == "-")
        }
    }

    private func tap(_ key: String) {
        message = nil
        switch key {
        case "⌫": if !answer.isEmpty { answer.removeLast() }
        case "−": answer = answer.hasPrefix("-") ? String(answer.dropFirst()) : "-" + answer
        default: if answer.count < 7 { answer += key }
        }
    }

    private func submit() {
        guard let value = Int(answer) else { return }
        if value == problem.answer {
            solved += 1
            if solved >= total {
                finished = true
                onPass(solved)
            } else {
                nextProblem()
            }
        } else {
            penalize("Nope (it was \(problem.answer)). +2 problems.", extra: 2)
        }
    }

    private func penalize(_ text: String, extra: Int) {
        total += extra
        message = text
        withAnimation(.default) { shake += 1 }
        nextProblem()
    }

    private func nextProblem() {
        problem = MathProblem.random()
        answer = ""
        secondsLeft = Self.secondsPerProblem
    }
}

struct MathProblem {
    let text: String
    let answer: Int

    static func random() -> MathProblem {
        switch Int.random(in: 0..<4) {
        case 0:
            let a = Int.random(in: 13...49), b = Int.random(in: 6...19)
            return MathProblem(text: "\(a) × \(b)", answer: a * b)
        case 1:
            let a = Int.random(in: 120...899), b = Int.random(in: 120...899)
            return MathProblem(text: "\(a) + \(b)", answer: a + b)
        case 2:
            let a = Int.random(in: 100...999), b = Int.random(in: 100...999)
            return MathProblem(text: "\(a) − \(b)", answer: a - b)
        default:
            let b = Int.random(in: 3...12), q = Int.random(in: 12...79)
            return MathProblem(text: "\(b * q) ÷ \(b)", answer: q)
        }
    }
}

struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(amount * .pi * 4), y: 0))
    }
}
