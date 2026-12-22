//
//  BoringCalendar.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 08/09/24.
//

import AppKit
import Defaults
import SwiftUI

struct Config: Equatable {
    //    var count: Int = 10  // 3 days past + today + 7 days future
    var past: Int = 7
    var future: Int = 14
    var steps: Int = 1  // Each step is one day
    var spacing: CGFloat = 0
    var showsText: Bool = true
    var offset: Int = 2  // Number of dates to the left of the selected date
}

struct WheelPicker: View {
    private static let cellWidth: CGFloat = 30
    private static let cellHeight: CGFloat = 48

    @EnvironmentObject var vm: BoringViewModel
    @Binding var selectedDate: Date
    @State private var dragOffset: CGFloat = 0
    @State private var haptics: Bool = false
    @Default(.useCustomAccentColor) private var useCustomAccentColor
    @Default(.customAccentColorData) private var customAccentColorData
    let config: Config

    private var reactiveAccent: Color {
        if useCustomAccentColor, let data = customAccentColorData {
            return NotchColorCodec.decode(data, fallback: .accentColor)
        }
        return .accentColor
    }

    private var reactiveAccentBackground: Color {
        if useCustomAccentColor, let data = customAccentColorData,
           let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return Color(nsColor: nsColor.withSystemEffect(.disabled))
        }
        return reactiveAccent.opacity(0.25)
    }

    var body: some View {
        let dateCount = Self.totalDateItems(config: config)
        let selectedIndex = Self.indexForDate(selectedDate, config: config)

        GeometryReader { geo in
            let viewportWidth = geo.size.width
            let step = Self.cellWidth + config.spacing
            let selectedCenterX = CGFloat(selectedIndex) * step + Self.cellWidth / 2
            let restingOffset = (viewportWidth / 2) - selectedCenterX

            HStack(spacing: config.spacing) {
                ForEach(0..<dateCount, id: \.self) { index in
                    let date = Self.dateForItemIndex(index: index, config: config)
                    let isSelected = index == selectedIndex
                    let cellCenterX = restingOffset + dragOffset + CGFloat(index) * step + Self.cellWidth / 2
                    let isWithinViewport = cellCenterX >= 0 && cellCenterX <= viewportWidth
                    dateButton(date: date, isSelected: isSelected) {
                        selectDate(date, animated: true)
                    }
                    .allowsHitTesting(isWithinViewport)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: 50)
            .offset(x: restingOffset + dragOffset)
            .animation(nil, value: viewportWidth)
            .frame(width: viewportWidth, height: 50, alignment: .leading)
            .clipped()
            .contentShape(Rectangle())
            .background(
                CalendarHorizontalScrollMonitor(
                    onScrollDelta: { delta in
                        handleScrollDelta(delta, dateCount: dateCount)
                    },
                    onScrollEnd: {
                        snapAfterScroll()
                    }
                )
            )
        }
        .frame(height: 50)
        .sensoryFeedback(.alignment, trigger: haptics)
    }

    private func selectDate(_ date: Date, animated: Bool) {
        let alreadySelected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
        if animated {
            withAnimation(.interactiveSpring(response: 0.26, dampingFraction: 0.90)) {
                dragOffset = 0
                if !alreadySelected {
                    selectedDate = date
                }
            }
        } else {
            dragOffset = 0
            if !alreadySelected {
                selectedDate = date
            }
        }
        if !alreadySelected && Defaults[.enableHaptics] {
            haptics.toggle()
        }
    }

    private func handleScrollDelta(_ delta: CGFloat, dateCount: Int) {
        guard dateCount > 0 else { return }
        let currentIndex = Self.indexForDate(selectedDate, config: config)
        let step = Self.cellWidth + config.spacing

        // Soft rubber-band resistance past the first/last day
        let pullingPastLeading = currentIndex == 0 && (dragOffset + delta) > 0
        let pullingPastTrailing = currentIndex == dateCount - 1 && (dragOffset + delta) < 0
        let appliedDelta = (pullingPastLeading || pullingPastTrailing) ? delta * 0.25 : delta

        var nextOffset = dragOffset + appliedDelta
        if pullingPastLeading {
            nextOffset = min(nextOffset, step * 0.45)
        } else if pullingPastTrailing {
            nextOffset = max(nextOffset, -step * 0.45)
        }

        // Step selectedDate seamlessly whenever the centered day crosses a cell midpoint
        let rawStepShift = Int((-nextOffset / step).rounded())
        let clampedNewIndex = max(0, min(currentIndex + rawStepShift, dateCount - 1))
        let actualShift = clampedNewIndex - currentIndex

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if actualShift != 0 {
                nextOffset += CGFloat(actualShift) * step
                let newDate = Self.dateForItemIndex(index: clampedNewIndex, config: config)
                if !Calendar.current.isDate(newDate, inSameDayAs: selectedDate) {
                    selectedDate = newDate
                    if Defaults[.enableHaptics] {
                        haptics.toggle()
                    }
                }
            }
            dragOffset = nextOffset
        }
    }

    private func snapAfterScroll() {
        guard dragOffset != 0 else { return }
        withAnimation(.interactiveSpring(response: 0.24, dampingFraction: 0.90)) {
            dragOffset = 0
        }
    }

    private func dateButton(
        date: Date, isSelected: Bool, onClick: @escaping () -> Void
    ) -> some View {
        let isToday = Calendar.current.isDateInToday(date)
        return Button(action: onClick) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? reactiveAccentBackground : Color.clear)
                VStack(spacing: 8) {
                    dayText(date: dateToString(for: date), isToday: isToday, isSelected: isSelected)
                    dateCircle(date: date, isToday: isToday, isSelected: isSelected)
                }
            }
            .frame(width: Self.cellWidth, height: Self.cellHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(PlainButtonStyle())
        .contentShape(Rectangle())
    }

    private func dayText(date: String, isToday: Bool, isSelected: Bool) -> some View {
        Text(date)
            .font(.caption)
            .lineLimit(1)
            .minimumScaleFactor(0.85)
            .foregroundColor(isSelected ? .white : Color(white: 0.65))
    }

    private func dateCircle(date: Date, isToday: Bool, isSelected: Bool) -> some View {
        ZStack {
            Circle()
                .fill(isToday ? reactiveAccent : .clear)
                .frame(width: 20, height: 20)
                .overlay(
                    Circle()
                        .stroke(Color.gray.opacity(0.3), lineWidth: 0)
                )
            Text("\(date.date)")
                .font(.body)
                .fontWeight(.medium)
                .monospacedDigit()
                .foregroundColor(isSelected ? .white : Color(white: isToday ? 0.9 : 0.65))
        }
    }

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "E"
        return formatter
    }()

    // MARK: - Index/Date mapping
    private static func indexForDate(_ date: Date, config: Config) -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let startDate = cal.startOfDay(for: cal.date(byAdding: .day, value: -config.past, to: today) ?? today)
        let target = cal.startOfDay(for: date)
        let days = cal.dateComponents([.day], from: startDate, to: target).day ?? 0
        return max(0, min(days / max(config.steps, 1), totalDateItems(config: config) - 1))
    }

    private static func dateForItemIndex(index: Int, config: Config) -> Date {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let startDate = cal.date(byAdding: .day, value: -config.past, to: today) ?? today
        return cal.date(byAdding: .day, value: index * max(config.steps, 1), to: startDate) ?? today
    }

    private static func totalDateItems(config: Config) -> Int {
        let range = config.past + config.future
        let step = max(config.steps, 1)
        return Int(ceil(Double(range) / Double(step))) + 1
    }

    private func dateToString(for date: Date) -> String {
        Self.weekdayFormatter.string(from: date)
    }
}

private struct CalendarHorizontalScrollMonitor: NSViewRepresentable {
    let onScrollDelta: (CGFloat) -> Void
    let onScrollEnd: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(on: view, onScrollDelta: onScrollDelta, onScrollEnd: onScrollEnd)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.update(view: nsView, onScrollDelta: onScrollDelta, onScrollEnd: onScrollEnd)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    @MainActor
    final class Coordinator {
        private var monitor: Any?
        private weak var view: NSView?
        private var onScrollDelta: ((CGFloat) -> Void)?
        private var onScrollEnd: (() -> Void)?
        private var isTrackingHorizontal = false
        private var endTask: Task<Void, Never>?

        func install(
            on view: NSView,
            onScrollDelta: @escaping (CGFloat) -> Void,
            onScrollEnd: @escaping () -> Void
        ) {
            self.view = view
            self.onScrollDelta = onScrollDelta
            self.onScrollEnd = onScrollEnd
            guard monitor == nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
                guard let self else { return event }
                return self.handle(event)
            }
        }

        func update(
            view: NSView,
            onScrollDelta: @escaping (CGFloat) -> Void,
            onScrollEnd: @escaping () -> Void
        ) {
            self.view = view
            self.onScrollDelta = onScrollDelta
            self.onScrollEnd = onScrollEnd
        }

        func remove() {
            endTask?.cancel()
            endTask = nil
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
            isTrackingHorizontal = false
        }

        private func scheduleIdleSnap() {
            endTask?.cancel()
            endTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(120))
                guard let self, !Task.isCancelled else { return }
                self.isTrackingHorizontal = false
                self.onScrollEnd?()
            }
        }

        private func handle(_ event: NSEvent) -> NSEvent? {
            guard let view, event.window === view.window else { return event }
            let localPoint = view.convert(event.locationInWindow, from: nil)
            let isInside = view.bounds.contains(localPoint)

            if !isInside && !isTrackingHorizontal {
                return event
            }

            if event.phase == .ended || event.phase == .cancelled {
                if isTrackingHorizontal && event.momentumPhase.isEmpty {
                    scheduleIdleSnap()
                }
                return isTrackingHorizontal ? nil : event
            }

            if event.momentumPhase == .ended || event.momentumPhase == .cancelled {
                if isTrackingHorizontal {
                    endTask?.cancel()
                    endTask = nil
                    isTrackingHorizontal = false
                    onScrollEnd?()
                    return nil
                }
                return event
            }

            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1.0 : 10.0
            let dx = event.scrollingDeltaX * scale
            let dy = event.scrollingDeltaY * scale

            if abs(dx) > 0.1 && abs(dx) >= abs(dy) {
                isTrackingHorizontal = true
                onScrollDelta?(dx)
                scheduleIdleSnap()
                return nil
            }

            return event
        }
    }
}

struct CalendarView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject private var calendarManager = CalendarManager.shared
    @State private var selectedDate = Date()
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading) {
                    Text(selectedDate.formatted(.dateTime.month(.abbreviated)))
                        .font(.title3)
                        .fontWeight(.semibold)
                        .foregroundColor(.white)
                    Text(selectedDate.formatted(.dateTime.year()))
                        .font(.title3)
                        .fontWeight(.light)
                        .foregroundColor(Color(white: 0.65))
                }
                .fixedSize(horizontal: true, vertical: false)

                WheelPicker(selectedDate: $selectedDate, config: Config())
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .black, location: 0.14),
                                .init(color: .black, location: 0.86),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 50)
            }
            .frame(height: 50)

            let filteredEvents = EventListView.filteredEvents(
                events: calendarManager.events,
                hideCompletedReminders: hideCompletedReminders,
                hideAllDayEvents: hideAllDayEvents
            )
            if filteredEvents.isEmpty {
                EmptyEventsView(selectedDate: selectedDate)
                    .padding(.top, 6)
                Spacer(minLength: 0)
            } else {
                EventListView(events: calendarManager.events)
            }
        }
        .listRowBackground(Color.clear)
        .frame(height: 120)
        .onChange(of: selectedDate) {
            Task {
                await calendarManager.updateCurrentDate(selectedDate)
            }
        }
        .onChange(of: vm.notchState) { _, newState in
            guard newState == .open else { return }
            let now = Date.now
            if Calendar.current.isDate(selectedDate, inSameDayAs: now) {
                Task { await calendarManager.updateCurrentDate(now) }
            } else {
                selectedDate = now
            }
        }
        .onAppear {
            Task {
                await calendarManager.updateCurrentDate(selectedDate)
            }
        }
    }
}

struct EmptyEventsView: View {
    let selectedDate: Date
    
    var body: some View {
        VStack {
            Image(systemName: "calendar.badge.checkmark")
                .font(.title)
                .foregroundColor(Color(white: 0.65))
            Text(Calendar.current.isDateInToday(selectedDate) ? String(localized: "No events today") : String(localized: "No events"))
                .font(.subheadline)
                .foregroundColor(.white)
            Text("Enjoy your free time!")
                .font(.caption)
                .foregroundColor(Color(white: 0.65))
        }
    }
}

struct EventListView: View {
    @Environment(\.openURL) private var openURL
    @ObservedObject private var calendarManager = CalendarManager.shared
    let events: [EventModel]
    @Default(.autoScrollToNextEvent) private var autoScrollToNextEvent
    @Default(.showFullEventTitles) private var showFullEventTitles
    @Default(.hideCompletedReminders) private var hideCompletedReminders
    @Default(.hideAllDayEvents) private var hideAllDayEvents


    static func filteredEvents(
        events: [EventModel],
        hideCompletedReminders: Bool = Defaults[.hideCompletedReminders],
        hideAllDayEvents: Bool = Defaults[.hideAllDayEvents]
    ) -> [EventModel] {
        events.filter { event in
            if event.type.isReminder {
                if case .reminder(let completed) = event.type {
                    return !completed || !hideCompletedReminders
                }
            }
            // Filter out all-day events if setting is enabled
            if event.isAllDay && hideAllDayEvents {
                return false
            }
            return true
        }
    }

    private var filteredEvents: [EventModel] {
        Self.filteredEvents(
            events: events,
            hideCompletedReminders: hideCompletedReminders,
            hideAllDayEvents: hideAllDayEvents
        )
    }

    private func scrollToRelevantEvent(proxy: ScrollViewProxy) {
        guard autoScrollToNextEvent, filteredEvents.count > 1 else { return }
        let now = Date()
        // Determine a single target using preferred search order:
        // 1) first non-all-day upcoming/in-progress event
        // 2) first all-day event
        // 3) last event (fallback)
        let nonAllDayUpcoming = filteredEvents.first(where: { !$0.isAllDay && $0.end > now })
        let firstAllDay = filteredEvents.first(where: { $0.isAllDay })
        let lastEvent = filteredEvents.last
        guard let target = nonAllDayUpcoming ?? firstAllDay ?? lastEvent,
              target.id != filteredEvents.first?.id else { return }

        Task { @MainActor in
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                proxy.scrollTo(target.id, anchor: .top)
            }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(Array(filteredEvents.enumerated()), id: \.element.id) { index, event in
                        if index > 0 {
                            Rectangle()
                                .fill(Color.gray.opacity(0.2))
                                .frame(height: 0.5)
                        }
                        Button(action: {
                            if let url = event.calendarAppURL() {
                                openURL(url)
                            }
                        }) {
                            eventRow(event)
                                .padding(.vertical, 5)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .id(event.id)
                        .buttonStyle(PlainButtonStyle())
                    }
                }
                .padding(.top, 4)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .onAppear {
                scrollToRelevantEvent(proxy: proxy)
            }
            .onChange(of: filteredEvents) { _, _ in
                scrollToRelevantEvent(proxy: proxy)
            }
        }
    }

    private func eventRow(_ event: EventModel) -> some View {
        if event.type.isReminder {
            let isCompleted: Bool
            if case .reminder(let completed) = event.type {
                isCompleted = completed
            } else {
                isCompleted = false
            }
            return AnyView(
                HStack(spacing: 8) {
                    ReminderToggle(
                        isOn: Binding(
                            get: { isCompleted },
                            set: { newValue in
                                Task {
                                    await calendarManager.setReminderCompleted(
                                        reminderID: event.id, completed: newValue
                                    )
                                }
                            }
                        ),
                        color: Color(event.calendar.color)
                    )
                    .opacity(1.0)  // Ensure the toggle is always fully opaque
                    HStack {
                        Text(event.title)
                            .font(.callout)
                            .foregroundColor(.white)
                            .lineLimit(showFullEventTitles ? nil : 1)
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            if event.isAllDay {
                                Text("All-day")
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                            } else {
                                Text(event.start, style: .time)
                                    .foregroundColor(.white)
                                    .font(.caption)
                                    .monospacedDigit()
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .opacity(
                        isCompleted
                            ? 0.4
                            : event.start < Date.now && Calendar.current.isDateInToday(event.start)
                                ? 0.6 : 1.0
                    )
                }
            )
        } else {
            return AnyView(
                HStack(alignment: .top, spacing: 4) {
                    Rectangle()
                        .fill(Color(event.calendar.color))
                        .frame(width: 3)
                        .cornerRadius(1.5)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title)
                            .font(.callout)
                            .fontWeight(.medium)
                            .foregroundColor(.white)
                            .lineLimit(showFullEventTitles ? nil : 2)

                        if let location = event.location, !location.isEmpty {
                            Text(location)
                                .font(.caption)
                                .foregroundColor(Color(white: 0.65))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        if event.isAllDay {
                            Text("All-day")
                                .font(.caption)
                                .fontWeight(.medium)
                                .foregroundColor(.white)
                                .lineLimit(1)
                        } else {
                            Text(event.start, style: .time)
                                .foregroundColor(.white)
                            Text(event.end, style: .time)
                                .foregroundColor(Color(white: 0.65))
                        }
                    }
                    .font(.caption)
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .fixedSize(horizontal: false, vertical: true)
                .opacity(
                    event.eventStatus == .ended && Calendar.current.isDateInToday(event.start)
                        ? 0.6 : 1.0)
            )
        }
    }
}

struct ReminderToggle: View {
    @Binding var isOn: Bool
    var color: Color

    var body: some View {
        Button(action: {
            isOn.toggle()
        }) {
            ZStack {
                // Outer ring
                Circle()
                    .strokeBorder(color, lineWidth: 2)
                    .frame(width: 14, height: 14)
                // Inner fill
                if isOn {
                    Circle()
                        .fill(color)
                        .frame(width: 8, height: 8)
                }
                Circle()
                    .fill(Color.black.opacity(0.001))
                    .frame(width: 14, height: 14)
            }
        }
        .buttonStyle(PlainButtonStyle())
        .padding(0)
        .accessibilityLabel(isOn ? "Mark as incomplete" : "Mark as complete")
    }
}

#Preview {
    CalendarView()
        .frame(width: 215, height: 130)
        .background(.black)
        .environmentObject(BoringViewModel())
}
