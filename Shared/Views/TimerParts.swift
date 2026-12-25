import SwiftUI

/// The phase switch on the left; on the Mac, "Link" on the right; on iPhone and iPad, the
/// timer's controls (length, or Adjust Time and Reset).
/// (Today's goal progress lives in Insights → Overview, with the other goals.)
struct PhaseHeader: View {
    var body: some View {
        GlassGroup(spacing: 2) {
            HStack {
                #if os(macOS)
                // While the Link card is open, its title takes the switcher's place.
                if LinkChrome.shared.isOpen {
                    LinkTitle()
                        .transition(.blurReplace)
                } else {
                    PhaseSwitcher()
                        .transition(.blurReplace)
                }
                #else
                PhaseSwitcher()
                #endif
                Spacer()
                #if os(macOS)
                if Preferences.shared.linkEnabled { LinkButton() }
                #else
                TimerHeaderTrailing()
                #endif
            }
        }
        .frame(height: Pill.height)
    }
}

/// The phase name doubles as a quick switch: click it to jump to Focus, Short Break or Long Break.
/// Switching stops the current session without recording it.
struct PhaseSwitcher: View {
    @Environment(TimerEngine.self) private var engine
    @Environment(Preferences.self) private var prefs

    private var phases: [Phase] {
        Phase.allCases.filter { phase in
            switch phase {
            case .focus: true
            case .shortBreak: prefs.shortBreaksEnabled || prefs.isFlowtime
            case .longBreak: prefs.longBreaksEnabled
            }
        }
    }

    var body: some View {
        Menu {
            Picker("Session", selection: Binding(
                get: { engine.phase },
                set: { phase in Haptics.play(.select); withAnimation(Pill.morph) { engine.select(phase) } }
            )) {
                ForEach(phases) { phase in
                    Label(phase.title, systemImage: phase.symbol).tag(phase)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 5) {
                Label(engine.phase.title, systemImage: engine.phase.symbol)
                    .contentTransition(.symbolEffect(.replace))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            // Same glass pill as the controls at the bottom.
            .pill()
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(phases.count < 2)
        .animation(Pill.morph, value: engine.phase)
        .help("Switch between focus and breaks")
        .accessibilityLabel("Session type: \(engine.phase.title)")
        .accessibilityHint("Choose focus, short break or long break")
    }
}

struct CycleDots: View {
    @Environment(TimerEngine.self) private var engine
    @Environment(Preferences.self) private var prefs
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let count = max(1, prefs.sessionsBeforeLongBreak)
        let filled = min(count, engine.completedInCycle)
        HStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(Color.ink(scheme).opacity(index < filled ? 1 : 0.18))
                    .frame(width: 6, height: 6)
                    .scaleEffect(index == filled - 1 ? 1.15 : 1)
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.4), value: filled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(filled) of \(count) sessions before a long break")
    }
}

/// "What's the one thing?" (with the project) while focusing, "What did you get done?" after a
/// session, a small suggestion during breaks. Takes no room at all when there's nothing to show.
struct IntentionField: View {
    @Environment(TimerEngine.self) private var engine
    @Environment(HistoryStore.self) private var history
    @Environment(Preferences.self) private var prefs
    @FocusState private var focused: Bool

    private enum Content: Equatable { case reflection(FocusRecord.ID), tip, intention }

    private var content: Content? {
        if let id = engine.lastRecordID, engine.phase == .focus, engine.state == .finished,
           prefs.reflectionActive, history.record(id) != nil {
            return .reflection(id)
        }
        if engine.phase.isBreak { return prefs.showIntention || prefs.reflectionActive ? .tip : nil }
        return prefs.showIntention || prefs.projectsActive ? .intention : nil
    }

    var body: some View {
        @Bindable var engine = engine
        let content = content
        VStack(spacing: 0) {
            if let content {
                Group {
                    switch content {
                    case .reflection(let id):
                        TextField("What did you get done?", text: Binding(
                            get: { history.record(id)?.note ?? "" },
                            set: { history.update(id, note: $0) }
                        ))
                        .textFieldStyle(.plain)
                        .focused($focused)
                        .onSubmit { focused = false }
                        .fieldBox(focused: focused)
                    case .tip:
                        Text(BreakTips.tip(for: engine.sessionStart))
                            .foregroundStyle(.secondary)
                    case .intention:
                        if prefs.showIntention {
                            // The field spans the whole box with the same room on both sides, so its
                            // text stays centred; the chip and ✕ sit on top in that room.
                            TextField("What's the one thing?", text: $engine.intention)
                                .textFieldStyle(.plain)
                                .focused($focused)
                                .onSubmit {
                                    focused = false
                                    if engine.state == .idle { engine.start() }
                                }
                                .padding(.horizontal, 16)
                                .frame(maxWidth: .infinity)
                                .overlay(alignment: .leading) {
                                    if prefs.projectsActive {
                                        ProjectChip()
                                            .padding(.leading, -6)
                                    }
                                }
                                .overlay(alignment: .trailing) {
                                    ZStack {
                                        if !engine.intention.isEmpty {
                                            Button {
                                                withAnimation(.snappy(duration: 0.2)) { engine.intention = "" }
                                                focused = true
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .font(.system(size: 13))
                                                    .symbolRenderingMode(.hierarchical)
                                                    .foregroundStyle(.secondary)
                                                    .frame(width: 22, height: 22)
                                                    .contentShape(Circle())
                                            }
                                            .buttonStyle(.plain)
                                            .help("Clear")
                                            .accessibilityLabel("Clear intention")
                                            .transition(.opacity.combined(with: .scale(0.6)))
                                        }
                                    }
                                    .padding(.trailing, -6)
                                    .animation(.snappy(duration: 0.2), value: engine.intention.isEmpty)
                                }
                            .fieldBox(focused: focused)
                            // Back to focus with nothing written yet: ready to type into.
                            .onAppear { if engine.intention.isEmpty && engine.state == .idle { focused = true } }
                        } else {
                            // Projects without the intention: just the picker, with its name.
                            ProjectChip(showsName: true)
                                .frame(maxWidth: .infinity)
                                .fieldBox(focused: false)
                        }
                    }
                }
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: Pill.height, maxHeight: Pill.height)
                .padding(.bottom, 10)
                .transition(.blurReplace.combined(with: .scale(0.96, anchor: .bottom)))
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.2), value: content)
        .animation(.easeInOut(duration: 0.2), value: focused)
    }
}

extension View {
    /// A quiet rounded box that brightens while you type.
    func fieldBox(focused: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Pill.height * 0.32, style: .continuous)
        return padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: Pill.height, maxHeight: Pill.height)
            .background(shape.fill(Color.primary.opacity(focused ? 0.08 : 0.045)))
            .overlay(shape.strokeBorder(Color.primary.opacity(focused ? 0.3 : 0.1), lineWidth: 1))
            .contentShape(shape)
    }
}

extension EnvironmentValues {
    /// Changes every time the timer is presented (each time the Mac popup opens).
    @Entry var presentationCount = 0
}

/// The menu behind Adjust Time: more or less time for the running or paused session.
struct AdjustTimeItems: View {
    @Environment(TimerEngine.self) private var engine

    var body: some View {
        Section("Add Time") {
            ForEach([1, 5, 10], id: \.self) { minutes in
                Button(title(minutes), systemImage: "plus") { engine.extend(by: Double(minutes) * 60) }
            }
        }
        Section("Remove Time") {
            ForEach([1, 5, 10], id: \.self) { minutes in
                Button(title(minutes), systemImage: "minus") { engine.shorten(by: Double(minutes) * 60) }
                    .disabled(minutes > engine.removableMinutes)
            }
        }
    }

    private func title(_ minutes: Int) -> String { minutes == 1 ? "1 Minute" : "\(minutes) Minutes" }
}
