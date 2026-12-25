import SwiftUI
import AVFoundation
import AVKit
import UIKit
import AudioToolbox
import Combine
import UserNotifications

// MARK: - Tone Glass palette

enum AppPalette {
    static let charcoal = Color(red: 46/255, green: 53/255, blue: 50/255)
    static let sage = Color(red: 114/255, green: 155/255, blue: 121/255)
    static let ice = Color(red: 174/255, green: 215/255, blue: 242/255)
    static let slate = Color(red: 104/255, green: 121/255, blue: 150/255)
    static let background = Color(red: 22/255, green: 27/255, blue: 27/255)
}


// MARK: - Local iOS notifications

final class LocalNotificationManager: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let shared = LocalNotificationManager()
    private let center = UNUserNotificationCenter.current()

    private override init() {
        super.init()
        center.delegate = self
    }

    func requestPermission(completion: @escaping (Bool) -> Void) {
        center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async { completion(granted) }
        }
    }

    func updateDailyReminder(enabled: Bool, hour: Int, minute: Int) {
        let identifier = "ToneGlass.DailyPracticeReminder"
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard enabled else { return }
        requestPermission { [weak self] granted in
            guard granted, let self else { return }
            let content = UNMutableNotificationContent()
            content.title = "Время взять гитару! 🎸"
            content.body = "Немного практики сегодня — и ты станешь ещё увереннее. Продолжи обучение в Академии."
            content.sound = .default
            content.userInfo = ["destination": "academy"]
            var components = DateComponents()
            components.hour = hour
            components.minute = minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            self.center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
        }
    }

    func sendTestNotification() {
        requestPermission { [weak self] granted in
            guard granted, let self else { return }
            let content = UNMutableNotificationContent()
            content.title = "ToneGlass 🎸"
            content.body = "Уведомления работают! Нажми, чтобы открыть Академию."
            content.sound = .default
            content.userInfo = ["destination": "academy"]
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
            self.center.add(UNNotificationRequest(identifier: "ToneGlass.Test.\(UUID().uuidString)", content: content, trigger: trigger))
        }
    }

    func sendAchievementNotification(_ name: String) {
        let content = UNMutableNotificationContent()
        content.title = "Новое достижение! 🏆"
        content.body = "Открыто достижение «\(name)»."
        content.sound = .default
        content.userInfo = ["destination": "profile"]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        center.add(UNNotificationRequest(identifier: "ToneGlass.Achievement.\(UUID().uuidString)", content: content, trigger: trigger))
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let destination = response.notification.request.content.userInfo["destination"] as? String
        DispatchQueue.main.async {
            if destination == "academy" {
                UserDefaults.standard.set(3, forKey: "ToneGlass.LastSelectedTab")
                UserDefaults.standard.set("Академия", forKey: "ToneGlass.LastSelectedTool")
            } else if destination == "profile" {
                UserDefaults.standard.set(4, forKey: "ToneGlass.LastSelectedTab")
            }
            completionHandler()
        }
    }
}

struct NotificationsSettingsView: View {
    @AppStorage("ToneGlass.Notifications.DailyEnabled") private var dailyEnabled = false
    @AppStorage("ToneGlass.Notifications.ReminderDate") private var reminderDate = Calendar.current.date(from: DateComponents(hour: 18, minute: 0)) ?? Date()
    @State private var permissionDenied = false

    private var hour: Int { Calendar.current.component(.hour, from: reminderDate) }
    private var minute: Int { Calendar.current.component(.minute, from: reminderDate) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Напоминания о занятиях", systemImage: "bell.badge.fill").font(.headline)
                    Text("Локальные уведомления будут приходить прямо на iPhone. Интернет и сервер не нужны.")
                        .font(.caption).foregroundStyle(.secondary)
                    Toggle("Ежедневное напоминание", isOn: $dailyEnabled)
                        .onChange(of: dailyEnabled) { _, enabled in
                            LocalNotificationManager.shared.updateDailyReminder(enabled: enabled, hour: hour, minute: minute)
                        }
                    if dailyEnabled {
                        DatePicker("Время напоминания", selection: $reminderDate, displayedComponents: .hourAndMinute)
                            .onChange(of: reminderDate) { _, _ in
                                LocalNotificationManager.shared.updateDailyReminder(enabled: true, hour: hour, minute: minute)
                            }
                    }
                }.padding(16).glassCard()

                VStack(alignment: .leading, spacing: 10) {
                    Label("Достижения", systemImage: "trophy.fill").font(.headline)
                    Text("Когда открывается новое достижение, ToneGlass отправляет отдельное уведомление.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(16).glassCard()

                Button { LocalNotificationManager.shared.sendTestNotification() } label: {
                    Label("Отправить тестовое уведомление", systemImage: "paperplane.fill")
                        .font(.headline).frame(maxWidth: .infinity).padding(16)
                        .background(AppPalette.ice.opacity(0.16), in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)

                if permissionDenied {
                    Text("Уведомления запрещены в iOS. Разреши их в Настройки → Уведомления → ToneGlass.")
                        .font(.caption).foregroundStyle(.orange)
                }
            }.padding(18)
        }
        .background(Color.clear)
        .navigationTitle("Уведомления")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            UNUserNotificationCenter.current().getNotificationSettings { settings in
                DispatchQueue.main.async { permissionDenied = settings.authorizationStatus == .denied }
            }
            if dailyEnabled {
                LocalNotificationManager.shared.updateDailyReminder(enabled: true, hour: hour, minute: minute)
            }
        }
    }
}


// MARK: - Persistent local game data

struct SavedTab: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var cells: [[String]]
    var durations: [[String]]? = nil
    var techniques: [[String]]? = nil
    var updatedAt: Date = Date()
}

struct TabSnapshot {
    let cells: [[String]]
    let durations: [[String]]
    let techniques: [[String]]
}

final class GameStore: ObservableObject {
    static let shared = GameStore()
    private let key = "ToneGlass.GameStore.v1"

    @Published var xp = 0 { didSet { save() } }
    @Published var stars = 0 { didSet { save() } }
    @Published var completedLevels: Set<String> = [] { didSet { save() } }
    @Published var partialLevels: Set<String> = [] { didSet { save() } }
    @Published var academyLessonStars: [String: Int] = [:] { didSet { save() } }
    @Published var streakDays = 0 { didSet { save() } }
    private var lastAcademyStudyDay = ""
    @Published var openedSecrets: Set<Int> = [] { didSet { save() } }
    @Published var completedSecretChallenges: Set<Int> = [] { didSet { save() } }
    @Published var achievements: Set<Int> = [] { didSet { save() } }
    @Published var savedTunings: [String: [String]] = [:] { didSet { save() } }
    @Published var savedTabs: [SavedTab] = [] { didSet { save() } }
    @Published var trainingHistory: [String] = [] { didSet { save() } }
    @Published var savedProgressions: [String] = [] { didSet { save() } }
    @Published var savedChords: [String] = [] { didSet { save() } }

    var level: Int { max(1, xp / 250 + 1) }

    private init() { load() }

    func completeLevel(world: Int, level: Int) {
        let id = "\(world)-\(level)"
        guard !completedLevels.contains(id) else { return }
        completedLevels.insert(id)
        partialLevels.remove(id)
        xp += 50
        stars += 3
        trainingHistory.insert("Пройден уровень \(level) — \(worlds[world-1])", at: 0)
        trainingHistory = Array(trainingHistory.prefix(100))
        if completedLevels.count == 1 { unlockAchievement(0) }
        if (1...10).allSatisfy({ completedLevels.contains("1-\($0)") }) { unlockAchievement(1) }
        if completedLevels.count >= 20 { unlockAchievement(2) }
        if (1...5).filter({ completedLevels.contains("2-\($0)") }).count >= 5 { unlockAchievement(3) }
        if (1...10).allSatisfy({ completedLevels.contains("2-\($0)") }) { unlockAchievement(4) }
        if completedLevels.count >= 15 { unlockAchievement(5) }
        if (1...10).allSatisfy({ completedLevels.contains("3-\($0)") }) { unlockAchievement(6) }
        if (1...10).allSatisfy({ completedLevels.contains("4-\($0)") }) { unlockAchievement(7) }
        if (1...5).filter({ worldIndex in (1...10).contains(where: { completedLevels.contains("\(worldIndex)-\($0)") }) }).count >= 3 { unlockAchievement(8) }
        if (1...10).allSatisfy({ completedLevels.contains("\(world)-\($0)") }) { unlockAchievement(9) }
        if stars >= 50 { unlockAchievement(10) }
        if stars >= 100 { unlockAchievement(11) }
        if completedLevels.count >= 5 { unlockAchievement(12) }
        if self.level >= 10 { unlockAchievement(13) }
        if (1...5).allSatisfy({ worldIndex in (1...10).allSatisfy { completedLevels.contains("\(worldIndex)-\($0)") } }) { unlockAchievement(14) }
    }

    func markPartial(world: Int, level: Int) {
        let id = "\(world)-\(level)"
        guard !completedLevels.contains(id) else { return }
        partialLevels.insert(id)
        trainingHistory.insert("Урок \(level) отмечен как пройденный частично", at: 0)
        trainingHistory = Array(trainingHistory.prefix(100))
    }

    func completeAcademyLesson(world: Int, level: Int, stars earnedStars: Int) {
        let id = "\(world)-\(level)"
        guard !completedLevels.contains(id) else { return }
        completedLevels.insert(id)
        partialLevels.remove(id)
        xp += 50
        let safeStars = max(1, min(3, earnedStars))
        academyLessonStars[id] = safeStars
        stars += safeStars
        trainingHistory.insert("Пройден урок \(level) — \(worlds[world-1])", at: 0)
        trainingHistory = Array(trainingHistory.prefix(100))
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        if lastAcademyStudyDay != today {
            let calendar = Calendar.current
            if let previousDate = formatter.date(from: lastAcademyStudyDay),
               calendar.isDate(previousDate, inSameDayAs: calendar.date(byAdding: .day, value: -1, to: Date()) ?? Date.distantPast) {
                streakDays += 1
            } else {
                streakDays = 1
            }
            lastAcademyStudyDay = today
        }
        if completedLevels.count == 1 { unlockAchievement(0) }
        if (1...10).allSatisfy({ completedLevels.contains("1-\($0)") }) { unlockAchievement(1) }
    }

    func unlockAchievement(_ id: Int) {
        guard !achievements.contains(id) else { return }
        achievements.insert(id)
        LocalNotificationManager.shared.sendAchievementNotification(achievementNames[id])
        trainingHistory.insert("Получено достижение: \(achievementNames[id])", at: 0)
        stars += 5
        xp += 25
    }


    private func save() {
        let data: [String: Any] = [
            "xp": xp, "stars": stars,
            "completedLevels": Array(completedLevels),
            "partialLevels": Array(partialLevels),
            "academyLessonStars": academyLessonStars,
            "streakDays": streakDays,
            "lastAcademyStudyDay": lastAcademyStudyDay,
            "openedSecrets": Array(openedSecrets),
            "completedSecretChallenges": Array(completedSecretChallenges),
            "achievements": Array(achievements),
            "savedTunings": savedTunings,
            "savedTabs": (try? JSONEncoder().encode(savedTabs)) ?? Data(),
            "trainingHistory": trainingHistory,
            "savedProgressions": savedProgressions,
            "savedChords": savedChords
        ]
        UserDefaults.standard.set(data, forKey: key)
    }

    private func load() {
        guard let data = UserDefaults.standard.dictionary(forKey: key) else { return }
        xp = data["xp"] as? Int ?? 0
        stars = data["stars"] as? Int ?? 0
        completedLevels = Set(data["completedLevels"] as? [String] ?? [])
        partialLevels = Set(data["partialLevels"] as? [String] ?? [])
        academyLessonStars = data["academyLessonStars"] as? [String: Int] ?? [:]
        streakDays = data["streakDays"] as? Int ?? 0
        lastAcademyStudyDay = data["lastAcademyStudyDay"] as? String ?? ""
        openedSecrets = Set(data["openedSecrets"] as? [Int] ?? [])
        completedSecretChallenges = Set(data["completedSecretChallenges"] as? [Int] ?? [])
        achievements = Set(data["achievements"] as? [Int] ?? [])
        savedTunings = data["savedTunings"] as? [String: [String]] ?? [:]
        if let blob = data["savedTabs"] as? Data { savedTabs = (try? JSONDecoder().decode([SavedTab].self, from: blob)) ?? [] }
        trainingHistory = data["trainingHistory"] as? [String] ?? []
        savedProgressions = data["savedProgressions"] as? [String] ?? []
        savedChords = data["savedChords"] as? [String] ?? []
    }

    func resetAcademy() {
        // Reset only Academy progress; keep tunings, tabs, chords and progressions.
        xp = 0
        stars = 0
        completedLevels = []
        partialLevels = []
        academyLessonStars = [:]
        streakDays = 0
        lastAcademyStudyDay = ""
        openedSecrets = []
        completedSecretChallenges = []
        achievements = []
        trainingHistory = []
    }

    func saveTab(name: String, cells: [[String]], durations: [[String]]? = nil, techniques: [[String]]? = nil) {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return }
        savedTabs.append(SavedTab(name: cleanName, cells: cells, durations: durations, techniques: techniques))
        trainingHistory.insert("Сохранена табулатура «\(cleanName)»", at: 0)
    }

    func deleteTab(_ tab: SavedTab) { savedTabs.removeAll { $0.id == tab.id } }

    func claimSecretReward(world: Int) -> Bool {
        guard openedSecrets.contains(world), !completedSecretChallenges.contains(world) else { return false }
        completedSecretChallenges.insert(world)
        xp += 75
        stars += 10
        trainingHistory.insert("Пройдено секретное испытание: \(worlds[world-1])", at: 0)
        return true
    }

}

let worlds = ["Знакомство с гитарой", "Первые аккорды", "Ноты на всех струнах", "Ритм и бой", "Первая песня"]
let worldSymbols = ["sun.max.fill", "music.note", "sparkles", "metronome.fill", "guitars.fill"]
let secretPrices = [30, 50, 70, 90, 120]
let achievementNames = [
    "Первые шаги", "Первый мир", "Двадцать уроков", "Аккордовый новичок", "Аккордовый мастер",
    "Постоянная практика", "Город ритма", "Горы гамм", "Исследователь", "Покоритель мира",
    "Звёздный ученик", "Коллекционер", "Пять уроков", "Опытный гитарист", "Легенда Tone Glass"
]
let achievementDetails = [
    "Пройди первый урок", "Полностью пройди мир «Знакомство с гитарой»", "Пройди 20 уроков", "Пройди 5 уроков мира «Первые аккорды»", "Полностью пройди мир «Первые аккорды»",
    "Пройди 15 уроков", "Полностью пройди мир «Ноты на всех струнах»", "Полностью пройди мир «Первые аккорды»", "Начни обучение в трёх разных мирах", "Полностью пройди любой мир",
    "Набери 50 звёзд", "Набери 100 звёзд", "Пройди 5 уроков", "Достигни 10 уровня", "Пройди все пять миров"
]

// MARK: - Root app

struct ContentView: View {
    @AppStorage("ToneGlass.AppearanceTheme") private var appearanceTheme = "Тёмная"
    @AppStorage("ToneGlass.Animations") private var animationsEnabled = true
    @StateObject private var tuner = TunerEngine()
    @StateObject private var game = GameStore.shared
    @AppStorage("ToneGlass.LastSelectedTab") private var selectedTab = 0

    var body: some View {
        NavigationStack {
        ZStack {
            LinearGradient(
                colors: appearanceTheme == "Светлая"
                    ? [Color(red: 0.96, green: 0.97, blue: 0.96), Color(red: 0.88, green: 0.92, blue: 0.89), Color(red: 0.92, green: 0.94, blue: 0.97)]
                    : [AppPalette.charcoal, AppPalette.background, AppPalette.slate.opacity(0.45)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ).ignoresSafeArea()
            if appearanceTheme != "Светлая" {
                Circle().fill(AppPalette.sage.opacity(0.16)).frame(width:260,height:260).blur(radius:85).offset(x:-150,y:-280)
            }
            VStack(spacing:0) {
                ZStack {
                    if selectedTab == 0 {
                        TunerView(tuner:tuner)
                            .transition(.opacity)
                    } else if selectedTab == 1 {
                        MetronomeView()
                            .transition(.opacity)
                    } else if selectedTab == 2 {
                        ChordsView()
                            .transition(.opacity)
                    } else if selectedTab == 3 {
                        ToolsView()
                            .transition(.opacity)
                    } else {
                        SettingsView(tuner:tuner)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .clipped()
                .animation(animationsEnabled ? .easeInOut(duration: 0.22) : nil, value: selectedTab)
                MainTabBar(selectedTab:$selectedTab)
            }
        }
        .onChange(of: selectedTab) { _, _ in
            // Останавливаем микрофон при смене вкладки.
            tuner.stop()
        }
        .preferredColorScheme(appearanceTheme == "Светлая" ? .light : .dark)
        .tint(AppPalette.ice)
        .onAppear { _ = LocalNotificationManager.shared; tuner.referenceFrequency = 440 }
        }
    }
}

struct MainTabBar: View {
    @Binding var selectedTab: Int
    private let titles = ["Тюнер","Метроном","Аккорды","Инструменты","Настройки"]
    private let icons = ["tuningfork","metronome.fill","music.note.list","wrench.and.screwdriver.fill","gearshape.fill"]
    var body: some View {
        HStack(spacing:2) {
            ForEach(0..<5,id:\.self) { i in
                Button { selectedTab=i } label: {
                    VStack(spacing:5) {
                        Image(systemName:icons[i]).font(.system(size:17,weight:.semibold))
                        Text(titles[i]).font(.system(size:9,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(selectedTab == i ? AppPalette.charcoal : Color.primary.opacity(0.68))
                    .frame(maxWidth:.infinity).padding(.vertical,11)
                    .background { if selectedTab == i { RoundedRectangle(cornerRadius:15).fill(LinearGradient(colors:[AppPalette.ice,AppPalette.sage],startPoint:.topLeading,endPoint:.bottomTrailing)) } }
                }.buttonStyle(.plain)
            }
        }.padding(6).background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:22)).overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.12),lineWidth:1)).padding(.horizontal,10).padding(.bottom,5)
    }
}

// MARK: - Tuner

struct TunerView: View {
    @ObservedObject var tuner: TunerEngine
    @StateObject private var game = GameStore.shared
    @State private var chromatic = false
    @AppStorage("ToneGlass.LastTuningName") private var tuningName = "Standard"
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @State private var tuningTab = 0
    @State private var selectedString = 5
    @State private var showAddTuning = false
    @State private var showTuningPicker = false
    @State private var newTuningName = "Мой строй"
    @State private var newTuningNotes = "E2 A2 D3 G3 B3 E4"
    private let builtIn: [String:[String]] = [
        "Standard":["E₂","A₂","D₃","G₃","B₃","E₄"],
        "Стандартный":["G₃","D₄","A₄","E₅"],
        "Drop D":["D₂","A₂","D₃","G₃","B₃","E₄"],
        "Drop C":["C₂","G₂","C₃","F₃","A₃","D₄"],
        "D Standard":["D₂","G₂","C₃","F₃","A₃","D₄"],
        "Open G":["D₂","G₂","D₃","G₃","B₃","D₄"],
        "Open D":["D₂","A₂","D₃","F♯₃","A₃","D₄"],
        "Half-step Down":["E♭₂","A♭₂","D♭₃","G♭₃","B♭₃","E♭₄"],
        "7 String Standard":["B₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "7 String Drop A":["A₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "7 String Drop G":["G₁","D₂","G₂","C₃","F₃","A₃","D₄"],
        "7 String A Standard":["A₁","D₂","G₂","C₃","F₃","A₃","D₄"],
        "8 String Standard":["F♯₁","B₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "8 String Drop E":["E₁","B₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "8 String Drop D":["D₁","A₁","D₂","G₂","C₃","F₃","A₃","D₄"],
        "9 String Standard":["C♯₁","F♯₁","B₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "9 String Drop B":["B₀","F♯₁","B₁","E₂","A₂","D₃","G₃","B₃","E₄"],
        "Bass 4 String Standard":["E₁","A₁","D₂","G₂"],
        "Bass 4 String Drop D":["D₁","A₁","D₂","G₂"],
        "Bass 4 String Half-step Down":["E♭₁","A♭₁","D♭₂","G♭₂"],
        "Bass 5 String Standard":["B₀","E₁","A₁","D₂","G₂"],
        "Bass 5 String Drop A":["A₀","E₁","A₁","D₂","G₂"],
        "Bass 5 String High C":["E₁","A₁","D₂","G₂","C₃"],
        "Bass 6 String Standard":["B₀","E₁","A₁","D₂","G₂","C₃"],
        "Bass 6 String Low F#":["F♯₀","B₀","E₁","A₁","D₂","G₂"],
        "Bass 6 String Drop A":["A₀","E₁","A₁","D₂","G₂","C₃"]
    ]
    private var standardMIDIs: [Int] { GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount) }
    private var standardNotes: [String] { standardMIDIs.map(GuitarSetup.noteName(for:)) }
    private var availablePresetNames: [String] {
        if instrumentType == "Скрипка" { return ["Стандартный"] }
        let isBass = instrumentType.localizedCaseInsensitiveContains("бас")
        return builtIn.filter { name, notes in
            notes.count == stringCount && (isBass ? name.hasPrefix("Bass ") : !name.hasPrefix("Bass ") && name != "Стандартный")
        }.keys.sorted()
    }
    private func notesForTuning(_ name: String) -> [String] {
        if name == "Стандартный" && instrumentType == "Скрипка" { return standardNotes }
        if let saved = game.savedTunings[name], saved.count == stringCount { return saved }
        if let preset = builtIn[name], preset.count == stringCount { return preset }
        return standardNotes
    }
    private var currentNotes: [String] { notesForTuning(tuningName) }
    private var targetNote: String { tuner.targetNote.isEmpty ? "—" : tuner.targetNote }
    private func updateTunerTarget() {
        if !currentNotes.indices.contains(selectedString) { selectedString = max(0, currentNotes.count - 1) }
        tuner.chromaticMode = chromatic
        tuner.targetMIDINotes = chromatic ? [] : (currentNotes.indices.contains(selectedString) ? [midiNumber(for: currentNotes[selectedString])].compactMap { $0 } : currentNotes.compactMap { midiNumber(for: $0) })
    }
    var body: some View {
        ScrollView {
            VStack(spacing:18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TONE").font(.caption2.bold()).tracking(2).foregroundStyle(AppPalette.ice)
                        Text("Тюнер").font(.system(size: 32, weight: .semibold, design: .rounded)).foregroundStyle(Color.primary)
                    }
                    Spacer()
                    if !chromatic {
                        Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { showTuningPicker.toggle() } } label: {
                            Label("Строй", systemImage: "slider.horizontal.3").font(.caption.bold()).foregroundStyle(AppPalette.charcoal).padding(.horizontal, 12).padding(.vertical, 9).background(AppPalette.ice, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, 20).padding(.top, 18)
                HStack { modeButton("Обычный",active:!chromatic) { chromatic=false }; modeButton("Хроматический",active:chromatic) { chromatic=true } }
                    .padding(5).background(.white.opacity(0.06),in:Capsule()).padding(.horizontal,20)
                VStack(spacing:8) {
                    Text((chromatic ? tuner.detectedNote : tuner.targetNote).isEmpty ? "—" : (chromatic ? tuner.detectedNote : tuner.targetNote)).font(.system(size:82,weight:.light,design:.rounded)).monospaced().foregroundStyle(tuner.isInTune && !chromatic ? AppPalette.sage : AppPalette.ice)
                    if !chromatic { Text("Слышно: \(tuner.detectedNote.isEmpty ? "—" : tuner.detectedNote)").font(.caption).foregroundStyle(Color.primary.opacity(0.55)) }
                    Text(tuner.frequency > 0 ? String(format:"%.1f Hz",tuner.frequency) : "Сыграйте ноту").foregroundStyle(Color.primary.opacity(0.65))
                    Text(tuner.statusText).font(.system(size:13,weight:.medium)).foregroundStyle(tuner.isInTune ? AppPalette.sage : AppPalette.ice)
                    TuningMeter(cents: tuner.cents, note: tuner.detectedNote.isEmpty ? "—" : tuner.detectedNote, status: tuner.statusText)
                        .padding(.horizontal, 22).padding(.top, 12)
                    if !chromatic {
                        HStack(spacing: 7) {
                            ForEach(currentNotes.indices.reversed(), id: \.self) { index in
                                Button { selectedString = index; updateTunerTarget() } label: {
                                    VStack(spacing: 3) {
                                        Text(currentNotes[index].replacingOccurrences(of: "₀", with: "").replacingOccurrences(of: "₁", with: "").replacingOccurrences(of: "₂", with: "").replacingOccurrences(of: "₃", with: "").replacingOccurrences(of: "₄", with: "")).font(.system(size: 13, weight: .bold))
                                        Text("\(stringCount-index)").font(.system(size: 9))
                                    }.frame(maxWidth: .infinity).padding(.vertical, 8).background(selectedString == index ? AppPalette.ice : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(selectedString == index ? AppPalette.charcoal : Color.primary)
                                }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal, 8).padding(.top, 4)
                    }
                }.padding(22).glassCard().padding(.horizontal,18)

                Button { tuner.isRunning ? tuner.stop() : tuner.start() } label: { Label(tuner.isRunning ? "Остановить" : "Начать настройку",systemImage:tuner.isRunning ? "pause.fill":"mic.fill").font(.headline).foregroundStyle(AppPalette.charcoal).frame(maxWidth:.infinity).padding(16).background(LinearGradient(colors:[AppPalette.ice,AppPalette.sage],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:17)) }.padding(.horizontal,18)
                if let error=tuner.errorMessage { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal,20) }
            }.padding(.bottom,15)
        }
        .overlay {
            if showTuningPicker {
                ZStack {
                    Color.black.opacity(0.56).ignoresSafeArea()
                        .onTapGesture { showTuningPicker = false }
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Выбор строя").font(.title3.bold())
                            Spacer()
                            Button { showTuningPicker = false } label: { Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary) }
                        }
                        Picker("Категория", selection: $tuningTab) {
                            Text("Готовые").tag(0)
                            Text("Мои строи").tag(1)
                        }.pickerStyle(.segmented)
                        let names = tuningTab == 0 ? availablePresetNames : game.savedTunings.filter { $0.value.count == stringCount }.keys.sorted()
                        if names.isEmpty {
                            Text("Нет сохранённых строев с \(stringCount) струнами.")
                                .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 65)
                        } else {
                            ScrollView {
                                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                                    ForEach(names, id: \.self) { name in
                                        Button {
                                            tuningName = name
                                            selectedString = max(0, stringCount - 1)
                                            updateTunerTarget()
                                            showTuningPicker = false
                                        } label: {
                                            VStack(spacing: 5) {
                                                Text(name).font(.subheadline.bold())
                                                Text(notesForTuning(name).joined(separator: " · ")).font(.system(size: 9)).lineLimit(2).multilineTextAlignment(.center)
                                            }
                                            .frame(maxWidth: .infinity, minHeight: 62)
                                            .padding(8)
                                            .background(tuningName == name ? AppPalette.ice.opacity(0.25) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                        }.buttonStyle(.plain)
                                            .contextMenu {
                                                if tuningTab == 1 {
                                                    Button("Удалить строй", role: .destructive) {
                                                        game.savedTunings.removeValue(forKey: name)
                                                        if tuningName == name { tuningName = "Standard"; updateTunerTarget() }
                                                    }
                                                }
                                            }
                                    }
                                }
                            }.frame(maxHeight: 230)
                        }
                        Button { showAddTuning = true } label: {
                            Label("Добавить свой строй", systemImage: "plus.circle.fill")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(12)
                        }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                    }
                    .padding(18)
                    .frame(maxWidth: 360)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(.white.opacity(0.16), lineWidth: 1))
                    .padding(.horizontal, 22)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
                .zIndex(10)
            }
        }
        .onAppear { selectedString = max(0, stringCount - 1); updateTunerTarget() }
        .onDisappear { tuner.stop() }
        .onChange(of:tuningName) { _,_ in updateTunerTarget() }
        .onChange(of:chromatic) { _,_ in updateTunerTarget() }
        .onChange(of:stringCount) { _,_ in selectedString = max(0, stringCount - 1); updateTunerTarget() }
        .onChange(of:instrumentType) { _,_ in selectedString = max(0, stringCount - 1); updateTunerTarget() }
        .alert("Добавить свой строй",isPresented:$showAddTuning) {
            TextField("Название",text:$newTuningName)
            TextField("Ноты через пробел",text:$newTuningNotes)
            Button("Отмена",role:.cancel) { }
            Button("Сохранить") {
                let notes=newTuningNotes.split(whereSeparator:\.isWhitespace).map(String.init)
                if !newTuningName.trimmingCharacters(in:.whitespaces).isEmpty && notes.count == stringCount && notes.allSatisfy({ midiNumber(for: $0) != nil }) {
                    game.savedTunings[newTuningName]=notes
                    tuningName=newTuningName; tuningTab=1
                }
            }
        } message: { Text("Введи ноты через пробел от самой толстой струны к самой тонкой. Сейчас нужно нот: \(stringCount).") }
    }
    private func modeButton(_ title:String,active:Bool,action:@escaping()->Void)->some View { Button(action:action) { Text(title).font(.caption.weight(.semibold)).foregroundStyle(active ? AppPalette.charcoal:Color.primary.opacity(0.7)).padding(.horizontal,15).padding(.vertical,9).background(active ? AppPalette.ice:Color.clear,in:Capsule()) }.buttonStyle(.plain) }
}

struct TuningMeter: View {
    let cents: Double
    let note: String
    let status: String
    private var normalized: Double { min(1, max(-1, cents / 50)) }
    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let width = proxy.size.width
                let height = proxy.size.height
                let radius = min(width * 0.48, height * 0.92)
                let center = CGPoint(x: width / 2, y: height * 0.91)
                ZStack {
                    Path { path in path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false) }
                        .stroke(.white.opacity(0.16), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                    Path { path in path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(180 + (normalized + 1) * 90), clockwise: false) }
                        .stroke(AppPalette.ice, style: StrokeStyle(lineWidth: 13, lineCap: .round))
                    ForEach(0..<11, id: \.self) { index in
                        let angle = Double(index) * .pi / 10 + .pi
                        let inner = radius - 19; let outer = radius - (index == 5 ? 2 : 8)
                        Path { path in
                            path.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner))
                            path.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outer, y: center.y + CGFloat(sin(angle)) * outer))
                        }.stroke(index == 5 ? AppPalette.sage : .white.opacity(0.5), style: StrokeStyle(lineWidth: index == 5 ? 3 : 1.5, lineCap: .round))
                    }
                    VStack(spacing: 2) {
                        Text(note).font(.system(size: 39, weight: .light, design: .rounded)).foregroundStyle(Color.primary)
                        Text(status).font(.caption.bold()).foregroundStyle(abs(cents) < 5 ? AppPalette.sage : AppPalette.ice)
                    }.position(x: center.x, y: height * 0.67)
                }
            }.frame(height: 125).animation(.spring(response: 0.22, dampingFraction: 0.82), value: normalized)
            Text(String(format: "%+.0f cents", cents)).font(.caption.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.65))
        }
    }
}

// MARK: - Lightweight synthesized guitar-note and metronome sounds

final class ToneSynth: ObservableObject {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44100.0
    private lazy var format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    init() {
        configureAudioSession()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        do {
            try engine.start()
            player.play()
        } catch {
            // Playback is retried when the first note or metronome click is requested.
        }
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // The app also uses the microphone, so keep a recording-capable session
            // while explicitly enabling audible output and Bluetooth routes.
            try session.setCategory(
                .playAndRecord,
                mode: .default,
                options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP, .mixWithOthers]
            )
            try session.setActive(true)
        } catch {
            // Do not crash the UI if iOS temporarily refuses an audio-session change.
        }
    }

    private func ensurePlaybackIsReady() {
        if !engine.isRunning {
            configureAudioSession()
            do { try engine.start() } catch { return }
        }
        if !player.isPlaying { player.play() }
    }
    func playNote(midi: Int, volume: Double) {
        ensurePlaybackIsReady()
        let frequency = 440.0 * pow(2.0, Double(midi - 69) / 12.0)
        let count = Int(sampleRate * 0.75)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
              let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        for i in 0..<count {
            let t = Double(i) / sampleRate
            let envelope = exp(-Double(i) / (sampleRate * 0.32))
            let fundamental = sin(2.0 * .pi * frequency * t)
            let second = 0.22 * sin(2.0 * .pi * frequency * 2.0 * t)
            let third = 0.08 * sin(2.0 * .pi * frequency * 3.0 * t)
            channel[i] = Float((fundamental + second + third) * envelope * max(0, min(1, volume)) * 0.55)
        }
        player.scheduleBuffer(buffer)
    }

    func click(accent: Bool, kind: String, volume: Double) {
        ensurePlaybackIsReady()
        guard volume > 0 else { return }
        let count = Int(sampleRate * 0.045)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)), let channel = buffer.floatChannelData?[0] else { return }
        buffer.frameLength = AVAudioFrameCount(count)
        let frequency = kind == "Бип" ? (accent ? 1500.0 : 950.0) : (kind == "Дерево" ? (accent ? 520.0 : 380.0) : (accent ? 1100.0 : 760.0))
        for i in 0..<count {
            let envelope = exp(-Double(i) / (kind == "Дерево" ? 420.0 : 850.0))
            let fundamental = sin(2.0 * .pi * frequency * Double(i) / sampleRate)
            let overtone = kind == "Дерево" ? 0.25 * sin(2.0 * .pi * frequency * 2.7 * Double(i) / sampleRate) : 0
            channel[i] = Float((fundamental + overtone) * envelope * max(0, min(1, volume)) * 0.65)
        }
        player.scheduleBuffer(buffer)
    }
}

// MARK: - Metronome

struct MetronomeView: View {
    @StateObject private var soundEngine = ToneSynth()
    @AppStorage("ToneGlass.MetronomeBPM") private var bpm = 100.0
    @State private var bpmText = "100"
    @FocusState private var bpmFocused:Bool
    @State private var running = false
    @State private var beat = 0
    @AppStorage("ToneGlass.MetronomeBeats") private var beatsPerBar = 4
    @AppStorage("ToneGlass.MetronomeSound") private var sound = "Клик"
    @AppStorage("ToneGlass.MetronomeVolume") private var volume = 0.7
    @State private var beatTimer: DispatchSourceTimer?
    private let timerQueue = DispatchQueue(label: "toneglass.metronome.clock", qos: .userInteractive)
    @State private var showSettings = false
    @AppStorage("ToneGlass.MetronomeBeatNumerator") private var beatNumerator = 4
    @AppStorage("ToneGlass.MetronomeBeatDenominator") private var beatDenominator = 4
    private let sounds = ["Клик","Дерево","Бип"]
    var body: some View {
        ScrollView {
            VStack(spacing:20) {
                HStack { screenHeader("Метроном","РИТМ"); Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3").font(.title3).foregroundStyle(AppPalette.ice).padding(12).background(.white.opacity(0.07), in: Circle()) }.padding(.trailing, 18) }
                VStack(spacing:10) {
                    Text("\(Int(bpm))").font(.system(size:76,weight:.light,design:.rounded)).monospacedDigit()
                    Text("УДАРОВ В МИНУТУ").font(.caption2.weight(.bold)).tracking(2).foregroundStyle(Color.primary.opacity(0.5))
                    HStack(spacing:18) {
                        Button { setBPM(bpm-1) } label: { Image(systemName:"minus.circle.fill").font(.system(size:34)) }
                        Slider(value:$bpm,in:30...1000,step:1).tint(AppPalette.sage)
                        Button { setBPM(bpm+1) } label: { Image(systemName:"plus.circle.fill").font(.system(size:34)) }
                    }
                    TextField("BPM",text:$bpmText).focused($bpmFocused).keyboardType(.numberPad).multilineTextAlignment(.center).font(.title3.monospacedDigit()).padding(12).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:12)).onChange(of:bpmText) { _,v in if let n=Int(v), (30...1000).contains(n) { bpm=Double(n) } }.onSubmit { if let n=Int(bpmText), (30...1000).contains(n) { setBPM(Double(n)) } else { bpmText="\(Int(bpm))" } }
                }.padding(20).glassCard().padding(.horizontal,18)
                HStack(spacing:12) { ForEach(0..<beatsPerBar,id:\.self) { i in Circle().fill(running && beat==i ? AppPalette.ice:AppPalette.sage.opacity(0.25)).frame(width:35,height:35).overlay(Circle().stroke(.white.opacity(0.18),lineWidth:1)).scaleEffect(running && beat==i ? 1.18:1) } }.animation(.easeInOut(duration:0.08),value:beat)
                Button { running ? stop() : start() } label: { Label(running ? "Остановить":"Старт",systemImage:running ? "pause.fill":"play.fill").font(.headline).foregroundStyle(AppPalette.charcoal).frame(maxWidth:.infinity).padding(16).background(AppPalette.ice,in:RoundedRectangle(cornerRadius:16)) }.padding(.horizontal,18)
                Text("Диапазон: 30–1000 BPM. Темп вводится числом или регулируется ползунком.").font(.caption).foregroundStyle(Color.primary.opacity(0.5)).padding(.horizontal,22)
            }.padding(.bottom,20)
        }.toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Готово") { if let value=Int(bpmText), (30...1000).contains(value) { setBPM(Double(value)) } else { bpmText="\(Int(bpm))" }; bpmFocused=false } } }
        .sheet(isPresented: $showSettings) {
            NavigationStack {
                Form {
                    Section("Размер такта") {
                        HStack(spacing: 0) {
                            Picker("Доли", selection: $beatNumerator) { ForEach(1...12, id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.wheel).frame(maxWidth: .infinity)
                            Text("/").font(.title.bold())
                            Picker("Длительность", selection: $beatDenominator) { ForEach([2,4,8,16], id: \.self) { Text("\($0)").tag($0) } }.pickerStyle(.wheel).frame(maxWidth: .infinity)
                        }.frame(height: 130)
                    }
                    Section("Звук") { Picker("Тип клика", selection: $sound) { ForEach(sounds, id: \.self) { Text($0).tag($0) } }; VStack(alignment: .leading) { Text("Громкость"); Slider(value: $volume, in: 0...1); Text("\(Int(volume * 100))%").font(.caption).foregroundStyle(.secondary) } }
                }.navigationTitle("Настройки метронома").navigationBarTitleDisplayMode(.inline).toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { beatsPerBar = beatNumerator; showSettings = false } } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .onAppear { bpmText="\(Int(bpm))"; beatNumerator = beatsPerBar }
        .onChange(of: bpm) { _, value in bpmText = "\(Int(value))"; if running { scheduleClock() } }
        .onChange(of: beatNumerator) { _, value in beatsPerBar = value; if running { scheduleClock() } }
        .onChange(of: beatsPerBar) { _, _ in if running { scheduleClock() } }
        .onChange(of: beatDenominator) { _, _ in if running { scheduleClock() } }
        .onChange(of: sound) { _, _ in if running { scheduleClock() } }
        .onChange(of: volume) { _, _ in if running { scheduleClock() } }
        .onDisappear { stop() }
    }
    private func setBPM(_ v:Double) { bpm=min(1000,max(30,v)); bpmText="\(Int(bpm))" }
    private func start() {
        guard !running else { return }
        running = true
        beat = beatsPerBar - 1
        scheduleClock()
    }
    private func scheduleClock() {
        beatTimer?.setEventHandler {}
        beatTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: timerQueue)
        let interval = (60.0 / max(30, min(1000, bpm))) * (4.0 / Double(max(1, beatDenominator)))
        let beats = max(1, beatsPerBar)
        let selectedSound = sound
        let selectedVolume = volume
        let synth = soundEngine
        var localBeat = beat
        timer.schedule(deadline: .now() + interval, repeating: .nanoseconds(Int(interval * 1_000_000_000)), leeway: .milliseconds(2))
        timer.setEventHandler {
            localBeat = (localBeat + 1) % beats
            let tick = localBeat
            // Generate the click on the dedicated serial audio queue; UI updates are separate.
            synth.click(accent: tick == 0, kind: selectedSound, volume: selectedVolume)
            DispatchQueue.main.async { self.beat = tick }
        }
        beatTimer = timer
        timer.resume()
    }
    private func stop() { running=false; beatTimer?.cancel(); beatTimer=nil }

    private func settingRow<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View { HStack { Text(title); Spacer(); content() } }
}

// MARK: - Chords: generator, lookup, recognition

let pitchNames = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

func midiNumber(for note:String) -> Int? {
    let normalized=note.replacingOccurrences(of:"♭",with:"b").replacingOccurrences(of:"♯",with:"#")
        .replacingOccurrences(of:"₀",with:"0").replacingOccurrences(of:"₁",with:"1").replacingOccurrences(of:"₂",with:"2").replacingOccurrences(of:"₃",with:"3").replacingOccurrences(of:"₄",with:"4").replacingOccurrences(of:"₅",with:"5").replacingOccurrences(of:"₆",with:"6").replacingOccurrences(of:"₇",with:"7").replacingOccurrences(of:"₈",with:"8").replacingOccurrences(of:"₉",with:"9")
    guard let first=normalized.first else { return nil }
    var root=String(first)
    var remainder=String(normalized.dropFirst())
    if let accidental=remainder.first, accidental=="#" || accidental=="b" {
        root.append(accidental); remainder=String(remainder.dropFirst())
    }
    guard let octave=Int(remainder) else { return nil }
    let flats:[String:String] = ["Db":"C♯","Eb":"D♯","Gb":"F♯","Ab":"G♯","Bb":"A♯"]
    let canonical=flats[root] ?? root.replacingOccurrences(of:"#",with:"♯")
    guard let pitch=pitchNames.firstIndex(of:canonical) else { return nil }
    return (octave+1)*12+pitch
}

enum GuitarSetup {
    static func openMIDINotes(instrumentType: String, stringCount: Int) -> [Int] {
        if instrumentType == "Скрипка" { return [55, 62, 69, 76] } // G3 D4 A4 E5
        if instrumentType == "Бас-гитара" {
            switch stringCount {
            case 5: return [23, 28, 33, 38, 43]       // B0 E1 A1 D2 G2
            case 6: return [23, 28, 33, 38, 43, 48]   // B0 E1 A1 D2 G2 C3
            default: return [28, 33, 38, 43]           // E1 A1 D2 G2
            }
        }
        switch stringCount {
        case 7: return [35, 40, 45, 50, 55, 59, 64]       // B1 ... E4
        case 8: return [30, 35, 40, 45, 50, 55, 59, 64]   // F#1 ... E4
        case 9: return [25, 30, 35, 40, 45, 50, 55, 59, 64] // C#1 ... E4
        default: return [40, 45, 50, 55, 59, 64]          // E2 ... E4
        }
    }

    static func noteName(for midi: Int) -> String {
        let pitch = ((midi % 12) + 12) % 12
        let octave = midi / 12 - 1
        return "\(pitchNames[pitch])\(octave)"
    }

    static func pitchName(for midi: Int) -> String {
        pitchNames[((midi % 12) + 12) % 12]
    }

    static func stringNumber(for index: Int, count: Int) -> Int {
        count - index
    }
}

func getChordName(for pitchClasses: Set<Int>) -> String {
    guard !pitchClasses.isEmpty else { return "—" }
    let templates: [(String, [Int])] = [
        ("", [0,4,7]), ("m", [0,3,7]), ("dim", [0,3,6]), ("aug", [0,4,8]),
        ("sus2", [0,2,7]), ("sus4", [0,5,7]), ("7", [0,4,7,10]),
        ("maj7", [0,4,7,11]), ("m7", [0,3,7,10]), ("m7♭5", [0,3,6,10])
    ]
    var best: (String, Int)?
    for root in 0..<12 {
        for (suffix, intervals) in templates {
            let expected = Set(intervals.map { (root + $0) % 12 })
            let overlap = expected.intersection(pitchClasses).count
            let extras = pitchClasses.subtracting(expected).count
            let score = overlap * 3 - extras * 2 - (expected.count - overlap)
            if score >= 5 && (best == nil || score > best!.1) {
                best = (pitchNames[root] + suffix, score)
            }
        }
    }
    return best?.0 ?? "Набор нот: " + pitchClasses.sorted().map { pitchNames[$0] }.joined(separator: " · ")
}

struct ChordsView: View {
    @State private var mode = 0
    @StateObject private var game = GameStore.shared
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @State private var selectedFrets: Set<String> = []
    @State private var chordName = "Am"
    @State private var selectedRoot = "C"
    @State private var selectedSuffix = ""
    @State private var shapeIndex = 0
    @State private var recognizedChord = "Ожидаю звук"
    @State private var recognizedNotes: [String] = []
    @StateObject private var recognizer = ChordRecognitionEngine()
    private let modes = ["Генератор", "Конструктор", "Распознавание"]
    private let chordSuffixes = ["", "m", "7", "maj7", "m7", "m7♭5", "dim", "aug", "sus2", "sus4", "6", "9"]
    private var selectedChordTones: [String] {
        let intervals: [Int] = ["": [0,4,7], "m": [0,3,7], "7": [0,4,7,10], "maj7": [0,4,7,11], "m7": [0,3,7,10], "m7♭5": [0,3,6,10], "dim": [0,3,6], "aug": [0,4,8], "sus2": [0,2,7], "sus4": [0,5,7], "6": [0,4,7,9], "9": [0,4,7,10,14]][selectedSuffix] ?? [0,4,7]
        let root = pitchNames.firstIndex(of: selectedRoot) ?? 0
        return intervals.map { pitchNames[(root + $0) % 12] }
    }
    private let chordShapes: [String:[[Int]]] = [
        "Am":[[-1,0,2,2,1,0],[-1,0,7,5,5,5]], "C":[[-1,3,2,0,1,0],[-1,3,5,5,5,3]],
        "G":[[3,2,0,0,0,3],[3,5,5,4,3,3]], "D":[[-1,-1,0,2,3,2],[5,5,7,7,7,5]],
        "Em":[[0,2,2,0,0,0],[7,7,9,9,8,7]], "E":[[0,2,2,1,0,0],[7,7,9,9,9,7]],
        "F":[[1,3,3,2,1,1],[-1,8,10,10,10,8]], "F#m":[[2,4,4,2,2,2],[-1,9,11,11,10,9]],
        "Dm":[[-1,-1,0,2,3,1],[5,5,7,7,6,5]], "A":[[-1,0,2,2,2,0],[5,7,7,6,5,5]],
        "D7":[[-1,-1,0,2,1,2],[5,5,7,5,7,5]], "E7":[[0,2,0,1,0,0],[7,7,9,7,9,7]]
    ]
    private var availableShapes: [[Int]] {
        if let exact = chordShapes[chordName] { return exact }
        let isMinor = selectedSuffix.hasPrefix("m") || selectedSuffix == "dim"
        let baseRoot = isMinor ? 9 : 0
        let baseShapes = isMinor ? (chordShapes["Am"] ?? []) : (chordShapes["C"] ?? [])
        let shift = ((pitchNames.firstIndex(of: selectedRoot) ?? 0) - baseRoot + 12) % 12
        return baseShapes.map { shape in shape.map { $0 < 0 ? -1 : min(24, $0 + shift) } }
    }
    private var currentShape: [Int] { let variants = availableShapes; return variants.isEmpty ? [-1,0,2,2,1,0] : variants[shapeIndex % variants.count] }
    private var openMIDIs: [Int] { GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount) }
    private var generatedPitchClasses: Set<Int> {
        Set(selectedFrets.compactMap { key in
            let parts = key.split(separator: "-")
            guard parts.count == 2, let string = Int(parts[0]), let fret = Int(parts[1]), openMIDIs.indices.contains(string) else { return nil }
            return (openMIDIs[string] + fret) % 12
        })
    }
    private var generatedMIDINotes: [Int] {
        selectedFrets.compactMap { key in
            let parts = key.split(separator: "-")
            guard parts.count == 2, let string = Int(parts[0]), let fret = Int(parts[1]), openMIDIs.indices.contains(string) else { return nil }
            return openMIDIs[string] + fret
        }.sorted()
    }
    var body: some View {
        ScrollView {
            VStack(spacing:18) {
                screenHeader("Аккорды", "ГИТАРА")
                Picker("Режим", selection:$mode) { ForEach(0..<3,id:\.self) { Text(modes[$0]).tag($0) } }.pickerStyle(.segmented).padding(.horizontal,18)
                if mode == 0 {
                    VStack(alignment:.leading,spacing:14) {
                        Text("Гриф · \(stringCount) струн · 24 лада").font(.headline)
                        FretboardEditor(selectedFrets:$selectedFrets, fretCount:24)
                        HStack { Button("Очистить") { selectedFrets=[] }.buttonStyle(.bordered); Spacer(); Text("Выбрано: \(selectedFrets.count)").foregroundStyle(AppPalette.ice) }
                        Text("Определённый аккорд").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                        Text(getChordName(for: generatedPitchClasses)).font(.system(size:30,weight:.semibold,design:.rounded)).foregroundStyle(AppPalette.ice)
                        Text("Ноты: \(generatedPitchClasses.sorted().map { pitchNames[$0] }.joined(separator: " · "))").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    }.padding(18).glassCard().padding(.horizontal,18)
                } else if mode == 1 {
                    VStack(alignment:.leading,spacing:14) {
                        Text("Основная нота").font(.headline)
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:7),count:4),spacing:8) {
                            ForEach(pitchNames,id:\.self) { note in
                                Button { selectedRoot=note; chordName=selectedRoot+selectedSuffix; shapeIndex=0 } label: {
                                    Text(note).font(.headline).frame(maxWidth:.infinity).padding(.vertical,11)
                                        .background(selectedRoot==note ? AppPalette.ice:.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
                                        .foregroundStyle(selectedRoot==note ? AppPalette.charcoal:Color.primary)
                                }.buttonStyle(.plain)
                            }
                        }
                        Text("Тип аккорда").font(.headline)
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:7),count:3),spacing:8) {
                            ForEach(chordSuffixes,id:\.self) { suffix in
                                Button { selectedSuffix=suffix; chordName=selectedRoot+suffix; shapeIndex=0 } label: {
                                    Text(suffix.isEmpty ? "Major" : suffix).font(.subheadline.bold()).frame(maxWidth:.infinity).padding(.vertical,10)
                                        .background(selectedSuffix==suffix ? AppPalette.sage.opacity(0.85):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10)).foregroundStyle(Color.primary)
                                }.buttonStyle(.plain)
                            }
                        }
                        Divider().overlay(.white.opacity(0.12))
                        Text(chordName).font(.system(size:42,weight:.light,design:.rounded)).foregroundStyle(AppPalette.ice)
                        Text("Ноты аккорда: " + selectedChordTones.joined(separator:" · ")).font(.caption).foregroundStyle(Color.primary.opacity(0.65))
                        Button { if !game.savedChords.contains(chordName) { game.savedChords.insert(chordName, at: 0) } } label: { Label("В избранное", systemImage: "star") }.buttonStyle(.bordered)
                        if !availableShapes.isEmpty {
                            ChordDiagram(frets: currentShape)
                            HStack { Button("←") { shapeIndex=(shapeIndex-1+availableShapes.count)%availableShapes.count }.buttonStyle(.bordered); Text("Аппликатура \(shapeIndex+1)/\(availableShapes.count)").font(.caption); Button("→") { shapeIndex=(shapeIndex+1)%availableShapes.count }.buttonStyle(.bordered) }
                        } else {
                            Text("Для этого аккорда можно подобрать аппликатуру на вкладке генератора грифа.").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                        }
                        Text("Выбирай ноту и тип карточками — вводить название вручную не нужно.").font(.caption).foregroundStyle(Color.primary.opacity(0.5))
                        if !game.savedChords.isEmpty {
                            Divider().overlay(.white.opacity(0.12))
                            Text("Избранные аккорды").font(.headline)
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))], spacing: 7) {
                                ForEach(game.savedChords, id: \.self) { item in
                                    HStack(spacing: 4) { Button(item) { let suffix = chordSuffixes.sorted { $0.count > $1.count }.first(where: { item.hasSuffix($0) }) ?? ""; selectedSuffix = suffix; selectedRoot = String(item.dropLast(suffix.count)); chordName = item; shapeIndex = 0 }; Button { game.savedChords.removeAll { $0 == item } } label: { Image(systemName: "xmark.circle.fill").font(.caption2) } }
                                        .font(.caption.bold()).padding(7).background(.white.opacity(0.06), in: Capsule())
                                }
                            }
                        }
                    }.padding(18).glassCard().padding(.horizontal,18)
                } else {
                    VStack(spacing:14) {
                        Image(systemName:"waveform.circle.fill").font(.system(size:65)).foregroundStyle(AppPalette.ice)
                        Text(recognizedChord).font(.title2.bold())
                        Text(recognizedNotes.isEmpty ? "Сыграй аккорд, удерживая струны одновременно." : "Ноты: " + recognizedNotes.joined(separator:" · ")).font(.caption).multilineTextAlignment(.center).foregroundStyle(Color.primary.opacity(0.6))
                        if let error = recognizer.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
                        Button(recognizer.isRunning ? "Остановить" : "Начать распознавание") {
                            if recognizer.isRunning { recognizer.stop() }
                            else { recognizer.start() }
                        }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                    }.padding(22).glassCard().padding(.horizontal,18)
                }
            }.padding(.bottom,18)
        }
        .onReceive(recognizer.$notes) { notes in
            recognizedNotes = notes.map { pitchNames[$0] }
            if !notes.isEmpty { recognizedChord = getChordName(for: Set(notes)) }
        }
        .onChange(of: mode) { _, value in if value != 2 { recognizer.stop() } }
        .onDisappear { recognizer.stop() }
    }
}

struct FretboardEditor: View {
    @Binding var selectedFrets: Set<String>
    var fretCount: Int = 24
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    private var openMIDIs: [Int] { GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount) }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(" ").frame(width: 34)
                    ForEach(0...fretCount, id: \.self) { fret in Text(fret == 0 ? "Откр." : "\(fret)").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.primary.opacity(0.65)).frame(width: 36, height: 22) }
                }
                VStack(spacing: 0) {
                    ForEach(openMIDIs.indices.reversed(), id: \.self) { string in
                        HStack(spacing: 0) {
                            Text("\(GuitarSetup.stringNumber(for: string, count: stringCount)) · \(GuitarSetup.pitchName(for: openMIDIs[string]))").font(.system(size: 8, weight: .bold)).foregroundStyle(AppPalette.ice).frame(width: 34)
                            ForEach(0...fretCount, id: \.self) { fret in
                                let id = "\(string)-\(fret)"
                                Button {
                                    if selectedFrets.contains(id) { selectedFrets.remove(id) }
                                    else { selectedFrets = Set(selectedFrets.filter { !$0.hasPrefix("\(string)-") }); selectedFrets.insert(id) }
                                } label: {
                                    ZStack {
                                        Rectangle().fill(LinearGradient(colors: [Color(red: 0.39, green: 0.23, blue: 0.13), Color(red: 0.25, green: 0.13, blue: 0.08)], startPoint: .top, endPoint: .bottom))
                                        if fret > 0 { Rectangle().fill(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 3).frame(maxWidth: .infinity, alignment: .leading) }
                                        Rectangle().fill(.white.opacity(0.32)).frame(height: string == 5 ? 1.5 : string == 0 ? 2.5 : 1.8)
                                        if selectedFrets.contains(id) { Circle().fill(AppPalette.ice).frame(width: 23, height: 23).overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1)).shadow(color: AppPalette.ice.opacity(0.35), radius: 5) }
                                    }.frame(width: 36, height: 31).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(red: 0.65, green: 0.43, blue: 0.25).opacity(0.65), lineWidth: 1))
            }.padding(7).background(Color(red: 0.12, green: 0.075, blue: 0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct ChordDiagram: View {
    let frets: [Int]
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6

    private var displayFrets: [Int] {
        if stringCount > frets.count {
            return Array(repeating: -1, count: stringCount - frets.count) + frets
        }
        return Array(frets.suffix(stringCount))
    }
    private var positiveFrets: [Int] { displayFrets.filter { $0 > 0 } }
    private var baseFret: Int { max(1, positiveFrets.min() ?? 1) }

    var body: some View {
        VStack(spacing: 8) {
            Text("Аппликатура · 5 ладов").font(.caption.bold()).foregroundStyle(.secondary)
            if baseFret > 1 {
                Text("Позиция от \(baseFret)-го лада").font(.caption2).foregroundStyle(AppPalette.ice)
            }
            GeometryReader { proxy in
                let width = proxy.size.width - 22
                let boardTop: CGFloat = 20
                let boardHeight: CGFloat = 160
                let fretGap = boardHeight / 5
                let stringGap = width / CGFloat(max(1, displayFrets.count - 1))
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(red: 0.20, green: 0.12, blue: 0.08))
                        .frame(width: width, height: boardHeight)
                        .position(x: width / 2, y: boardTop + boardHeight / 2)

                    ForEach(displayFrets.indices, id: \.self) { stringIndex in
                        Path { path in
                            let x = CGFloat(stringIndex) * stringGap
                            path.move(to: CGPoint(x: x, y: boardTop))
                            path.addLine(to: CGPoint(x: x, y: boardTop + boardHeight))
                        }
                        .stroke(Color(red: 0.78, green: 0.68, blue: 0.52).opacity(0.9),
                                lineWidth: stringIndex == 0 || stringIndex == displayFrets.count - 1 ? 2 : 1)
                    }

                    ForEach(0...5, id: \.self) { fretLine in
                        Path { path in
                            let y = boardTop + CGFloat(fretLine) * fretGap
                            path.move(to: CGPoint(x: 0, y: y))
                            path.addLine(to: CGPoint(x: width, y: y))
                        }
                        .stroke(.white.opacity(fretLine == 0 && baseFret == 1 ? 0.95 : 0.42),
                                lineWidth: fretLine == 0 && baseFret == 1 ? 3 : 1)
                    }

                    ForEach(0..<5, id: \.self) { row in
                        Text("\(baseFret + row)")
                            .font(.system(size: 9, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color.primary.opacity(0.72))
                            .frame(width: 18, alignment: .trailing)
                            .position(x: -13, y: boardTop + (CGFloat(row) + 0.5) * fretGap)
                    }

                    ForEach(displayFrets.indices, id: \.self) { stringIndex in
                        let fret = displayFrets[stringIndex]
                        let x = CGFloat(stringIndex) * stringGap
                        if fret == 0 || fret == -1 {
                            Text(fret == 0 ? "○" : "×")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.white.opacity(0.9))
                                .position(x: x, y: 9)
                        } else {
                            let row = fret - baseFret
                            if row >= 0 && row < 5 {
                                Circle()
                                    .fill(AppPalette.ice)
                                    .frame(width: 19, height: 19)
                                    .overlay(Circle().stroke(.white.opacity(0.75), lineWidth: 0.8))
                                    .overlay(Text("\(fret)").font(.system(size: 8, weight: .heavy, design: .rounded)).foregroundStyle(AppPalette.charcoal))
                                    .position(x: x, y: boardTop + (CGFloat(row) + 0.5) * fretGap)
                            }
                        }
                    }
                }
                .padding(.leading, 22)
            }
            .frame(width: 170, height: 182)
            .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 12) {
                Label("Открытая струна", systemImage: "circle").font(.caption2)
                Label("Не играть", systemImage: "xmark").font(.caption2)
            }
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }
}

final class ChordRecognitionEngine: ObservableObject {
    @Published var notes: [Int] = []
    @Published var isRunning = false
    @Published var errorMessage: String?
    private let engine = AVAudioEngine()
    private var lastUpdate = Date.distantPast
    func start() {
        errorMessage = nil
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self else { return }
                guard granted else { self.errorMessage = "Разреши доступ к микрофону в настройках iPhone."; return }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode:.measurement, options:[.defaultToSpeaker, .allowBluetooth])
                    try session.setActive(true)
                    let input = self.engine.inputNode
                    let format = input.outputFormat(forBus:0)
                    input.removeTap(onBus:0)
                    input.installTap(onBus:0, bufferSize:8192, format:format) { [weak self] buffer,_ in
                        guard let self, let channel = buffer.floatChannelData?[0] else { return }
                        let count = Int(buffer.frameLength)
                        let samples = Array(UnsafeBufferPointer(start:channel,count:count))
                        let found = Self.detectNotes(samples:samples, sampleRate:format.sampleRate)
                        if !found.isEmpty && Date().timeIntervalSince(self.lastUpdate) > 0.12 {
                            self.lastUpdate = Date()
                            DispatchQueue.main.async { self.notes = found }
                        }
                    }
                    self.engine.prepare(); try self.engine.start(); self.isRunning = true
                } catch { self.errorMessage = "Ошибка микрофона: \(error.localizedDescription)" }
            }
        }
    }
    func stop() { if engine.isRunning { engine.stop(); engine.inputNode.removeTap(onBus:0) }; isRunning=false; notes=[] }
    private static func detectNotes(samples:[Float],sampleRate:Double)->[Int] {
        guard samples.count >= 4096 else { return [] }
        let rms = sqrt(samples.reduce(0.0) { $0 + Double($1*$1) } / Double(samples.count))
        guard rms > 0.0015 else { return [] }
        var energies:[(Int,Double)] = []
        // Goertzel analysis across guitar fundamentals (MIDI 40...84).
        for midi in 40...84 {
            let frequency = 440.0 * pow(2.0, Double(midi-69)/12.0)
            let omega = 2.0 * Double.pi * frequency / sampleRate
            let coeff = 2.0 * cos(omega)
            var q0=0.0, q1=0.0, q2=0.0
            for sample in samples {
                q0 = Double(sample) + coeff*q1 - q2
                q2=q1; q1=q0
            }
            let power = q1*q1 + q2*q2 - coeff*q1*q2
            energies.append((midi, power))
        }
        let sorted = energies.sorted { $0.1 > $1.1 }
        var chosen:[Int] = []
        for candidate in sorted {
            if chosen.count >= 6 { break }
            let pc = candidate.0 % 12
            if candidate.1 > sorted[0].1 * 0.035 && !chosen.contains(where: { $0 % 12 == pc }) { chosen.append(candidate.0) }
        }
        return chosen.map { $0 % 12 }.sorted()
    }
}

// MARK: - Tools hub

struct ToolsView: View {
    @AppStorage("ToneGlass.LastSelectedTool") private var selectedTool = ""
    private let tools = [
        ("Визуализатор грифа","guitars.fill","Ноты на всех 24 ладах"),
        ("Редактор табулатур","music.note.list","Создавай и сохраняй табы"),
        ("Каподастр","slider.horizontal.3","Транспонирование аккордов"),
        ("Библиотека интервалов","waveform.path","Интервалы на грифе"),
        ("Тренажёр гамм","pianokeys","Изучение гамм на грифе"),
        ("Генератор последовательностей","shuffle","Создание и сохранение аккордовых цепочек"),
        ("Студия записи","waveform","Запись и сведение гитарных дорожек")
    ]
    var body: some View {
        Group {
            if !selectedTool.isEmpty {
                ToolDetailView(title:selectedTool,onBack:{ withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { self.selectedTool="" } })
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:16) {
                        screenHeader("Инструменты","TONE GLASS")
                        ForEach(Array(tools.enumerated()),id:\.offset) { index,item in
                            Button { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { selectedTool=item.0 } } label: {
                                HStack(spacing:14) {
                                    Image(systemName:item.1).font(.system(size:23)).foregroundStyle(AppPalette.ice).frame(width:48,height:48).background(AppPalette.ice.opacity(0.12),in:RoundedRectangle(cornerRadius:14))
                                    VStack(alignment:.leading,spacing:4) { Text(item.0).font(.headline).foregroundStyle(Color.primary); Text(item.2).font(.caption).foregroundStyle(Color.primary.opacity(0.55)) }
                                    Spacer(); Image(systemName:"chevron.right").foregroundStyle(Color.primary.opacity(0.4))
                                }.padding(15).glassCard()
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal,18).padding(.bottom,18)
                }
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.86), value: selectedTool)
    }
}

struct ToolDetailView: View {
    let title:String
    let onBack:()->Void
    var body: some View {
        VStack(spacing:0) {
            HStack { Button(action:onBack) { Label("Инструменты",systemImage:"chevron.left") }; Spacer() }.padding(.horizontal,18).padding(.top,14)
            switch title {
            case "Визуализатор грифа": FretVisualizerView()
            case "Редактор табулатур": TabEditorView()
            case "Студия записи": RecordingStudioView()
            case "Каподастр": CapoView()
            case "Библиотека интервалов": IntervalsView()
            case "Тренажёр гамм": ScalesView()
            default: ProgressionView()
            }
        }
    }
}

// MARK: - Academy

struct IslandArtwork: View {
    let world: Int
    private var accent: Color { [AppPalette.sage, AppPalette.ice, .orange, .purple, .pink][max(0, min(4, world))] }
    private var symbol: String { worldSymbols[max(0, min(worldSymbols.count - 1, world))] }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let height = proxy.size.height
            ZStack {
                Circle()
                    .fill(accent.opacity(0.16))
                    .frame(width: width * 0.86, height: width * 0.86)
                    .blur(radius: 24)
                    .offset(y: height * 0.08)

                Ellipse()
                    .fill(Color.black.opacity(0.22))
                    .frame(width: width * 0.78, height: height * 0.18)
                    .blur(radius: 10)
                    .offset(y: height * 0.34)

                Ellipse()
                    .fill(LinearGradient(colors: [
                        Color(red: 0.49, green: 0.37, blue: 0.25),
                        Color(red: 0.20, green: 0.16, blue: 0.13)
                    ], startPoint: .top, endPoint: .bottom))
                    .frame(width: width * 0.82, height: height * 0.25)
                    .offset(y: height * 0.27)

                Ellipse()
                    .fill(LinearGradient(colors: [
                        Color(red: 0.38, green: 0.72, blue: 0.48),
                        Color(red: 0.12, green: 0.37, blue: 0.27)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: width * 0.88, height: height * 0.34)
                    .offset(y: height * 0.10)

                Path { path in
                    path.move(to: CGPoint(x: width * 0.12, y: height * 0.55))
                    path.addCurve(to: CGPoint(x: width * 0.88, y: height * 0.55),
                                  control1: CGPoint(x: width * 0.30, y: height * 0.10),
                                  control2: CGPoint(x: width * 0.68, y: height * 0.08))
                    path.addLine(to: CGPoint(x: width * 0.82, y: height * 0.68))
                    path.addCurve(to: CGPoint(x: width * 0.18, y: height * 0.68),
                                  control1: CGPoint(x: width * 0.62, y: height * 0.78),
                                  control2: CGPoint(x: width * 0.35, y: height * 0.78))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.42)],
                                     startPoint: .top, endPoint: .bottom))

                ForEach(0..<5, id: \.self) { index in
                    Circle()
                        .fill(index.isMultiple(of: 2) ? Color.white.opacity(0.85) : accent.opacity(0.9))
                        .frame(width: index.isMultiple(of: 2) ? 4 : 3,
                               height: index.isMultiple(of: 2) ? 4 : 3)
                        .offset(x: CGFloat([-0.34, 0.31, -0.20, 0.22, 0.02][index]) * width,
                                y: CGFloat([-0.30, -0.25, 0.00, 0.08, -0.42][index]) * height)
                }

                Image(systemName: symbol)
                    .font(.system(size: min(width, height) * 0.30, weight: .light))
                    .foregroundStyle(Color.white)
                    .shadow(color: accent.opacity(0.85), radius: 12)
                    .offset(y: -height * 0.12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityLabel("Остров мира \(world + 1)")
    }
}

// MARK: - Academy lesson content (World 1)
private enum AcademyTaskKind: String {
    case info, listen, play, beat, question, chord, selfCheck
}

private struct AcademyTask: Identifiable {
    let id: String
    let kind: AcademyTaskKind
    let title: String
    let text: String
    var icon: String = "music.note"
    var imagePlaceholder: String? = nil
    var referenceMIDIs: [Int] = []
    var expectedNotes: [String] = []
    var choices: [String] = []
    var correctChoice: Int = 0
    var hint: String = ""
    var beatCount: Int = 8
    var bpm: Int = 60
    var chordPitchClasses: [Int] = []
    var centsTolerance: Double? = nil
}

private struct AcademyLesson: Identifiable {
    let id: Int
    let title: String
    let tasks: [AcademyTask]
    var isBoss: Bool = false
}

private enum AcademyContent {
    private static func info(_ id: String, _ title: String, _ text: String, icon: String = "music.note") -> AcademyTask {
        AcademyTask(id: id, kind: .info, title: title, text: text, icon: icon)
    }

    private static func play(_ id: String, _ title: String, _ text: String,
                             notes: [String] = [], hint: String = "",
                             cents: Double? = nil) -> AcademyTask {
        AcademyTask(id: id, kind: .play, title: title, text: text, icon: "mic.fill",
                    expectedNotes: notes, hint: hint, centsTolerance: cents)
    }

    private static func chord(_ id: String, _ name: String, _ text: String,
                              pitches: [Int], hint: String = "") -> AcademyTask {
        AcademyTask(id: id, kind: .chord, title: name, text: text, icon: "guitars.fill",
                    hint: hint, chordPitchClasses: pitches)
    }

    private static func beat(_ id: String, _ title: String, _ text: String,
                             count: Int = 8, bpm: Int = 60, hint: String = "") -> AcademyTask {
        AcademyTask(id: id, kind: .beat, title: title, text: text, icon: "metronome",
                    hint: hint, beatCount: count, bpm: bpm)
    }

    private static func selfCheck(_ id: String, _ title: String, _ text: String) -> AcademyTask {
        AcademyTask(id: id, kind: .selfCheck, title: title, text: text, icon: "hand.tap.fill")
    }

    private static func listen(_ id: String, _ title: String, _ text: String, midi: [Int]) -> AcademyTask {
        AcademyTask(id: id, kind: .listen, title: title, text: text, icon: "ear.fill", referenceMIDIs: midi)
    }

    private static func question(_ id: String, _ title: String, _ text: String,
                                 choices: [String], correct: Int) -> AcademyTask {
        AcademyTask(id: id, kind: .question, title: title, text: text, icon: "checkmark.circle.fill",
                    choices: choices, correctChoice: correct)
    }

    // Pitch classes: C=0, C#=1 ... B=11.
    // Em = E-G-B, Am = A-C-E, E = E-G#-B, A = A-C#-E, D = D-F#-A.
    static let worldOne: [AcademyLesson] = [
        .init(id: 1, title: "Разминка и настройка", tasks: [
            play("1-1", "Проверка микрофона", "Прозвони любую струну. Приложение должно уверенно услышать ноту.", hint: "Поднеси микрофон ближе к гитаре и сыграй одну струну отдельно."),
            play("1-2", "Настрой шестую струну E", "Сыграй открытую шестую струну E2. Добейся отклонения не больше ±10 центов.", notes: ["E2"], hint: "Шестая струна — самая толстая. Цель: E2.", cents: 10),
            play("1-3", "Настрой пятую и четвёртую", "Сыграй по очереди открытую пятую A2 и четвёртую D3 струны.", notes: ["A2", "D3"], hint: "Порядок: A2, затем D3."),
            play("1-4", "Настрой три тонкие струны", "Сыграй по очереди третью G3, вторую B3 и первую E4 струны.", notes: ["G3", "B3", "E4"], hint: "Порядок: G3, B3, E4."),
            play("1-5", "Вся гитара", "Пройди все открытые струны от шестой к первой. Постарайся уложиться в две минуты.", notes: ["E2", "A2", "D3", "G3", "B3", "E4"], hint: "Не торопись: каждая нота должна прозвучать отдельно."),
            play("1-6", "Паук по шестой струне", "Сыграй на шестой струне лады 1–2–3–4: F, F#, G, G#.", notes: ["F2", "F#2", "G2", "G#2"], hint: "Играй по одной ноте, не перескакивай через лад.")
        ]),
        .init(id: 2, title: "Em: чистый звук", tasks: [
            info("2-1", "Форма Em", "Для Em прижми вторую струну на втором ладу и третью струну на втором ладу. Все шесть струн можно играть."),
            chord("2-2", "Поставь Em и прозвони", "Поставь Em и сыграй аккорд. Микрофон проверяет, слышны ли ноты E, G и B.", pitches: [4, 7, 11], hint: "Не касайся соседних струн подушечками пальцев."),
            chord("2-3", "Проверка Em ещё раз", "Сыграй Em ещё раз, прислушиваясь к каждой струне. Микрофон ищет ноты аккорда.", pitches: [4, 7, 11], hint: "Если звук глухой, чуть измени угол пальца."),
            chord("2-4", "Удержи Em", "Удерживай форму Em и повторно прозвони аккорд.", pitches: [4, 7, 11], hint: "Держи пальцы близко к металлическим порожкам ладов."),
            selfCheck("2-5", "Пять чистых повторов", "Поставь и сними Em пять раз. После пяти повторов нажми «Готово»."),
            chord("2-6", "Тихий Em", "Сыграй Em мягким ударом, чтобы аккорд звучал негромко, но ноты оставались различимыми.", pitches: [4, 7, 11], hint: "Слегка коснись струн медиатором; не ударяй сильно.")
        ]),
        .init(id: 3, title: "Am: чистый звук", tasks: [
            info("3-1", "Форма Am", "Для Am поставь пальцы на второй лад четвёртой струны, второй лад третьей и первый лад второй струны. Играй пять струн, начиная с пятой."),
            chord("3-2", "Поставь Am и прозвони", "Сыграй Am. Микрофон ищет ноты A, C и E.", pitches: [9, 0, 4], hint: "Не задевай шестую струну."),
            chord("3-3", "Проверка Am", "Повтори аккорд и следи, чтобы пальцы не приглушали соседние струны.", pitches: [9, 0, 4], hint: "Прижимай струны кончиками пальцев."),
            chord("3-4", "Удержи Am", "Сохрани форму Am и сыграй аккорд ещё раз.", pitches: [9, 0, 4], hint: "Не меняй положение пальцев во время удара."),
            selfCheck("3-5", "Пять чистых повторов", "Поставь и сними Am пять раз. После пяти повторов нажми «Готово»."),
            question("3-6", "Em или Am?", "Какая нота входит в Am, но не входит в Em?", choices: ["C", "G", "B"], correct: 0)
        ]),
        .init(id: 4, title: "Смена Em ↔ Am", tasks: [
            selfCheck("4-1", "Смена без звука", "Переставь пальцы Em → Am → Em десять раз без ударов по струнам. Затем нажми «Готово»."),
            chord("4-2", "Em на четыре доли", "Сыграй Em и проверь, что все три ноты аккорда звучат чисто.", pitches: [4, 7, 11], hint: "Считай: раз, два, три, четыре."),
            chord("4-3", "Am на четыре доли", "Сыграй Am и проверь, что все три ноты аккорда звучат чисто.", pitches: [9, 0, 4], hint: "Начинай удар с пятой струны."),
            beat("4-4", "Смена на две доли", "Чередуй Em и Am, меняя аккорд каждые две доли. Метроном — 60 BPM.", count: 8, bpm: 60, hint: "Готовь пальцы к следующему аккорду заранее."),
            beat("4-5", "Смена на одну долю", "Чередуй Em и Am, меняя аккорд на каждую долю. Метроном — 60 BPM.", count: 8, bpm: 60),
            selfCheck("4-6", "Двадцать чистых смен", "Сделай двадцать смен Em ↔ Am за минуту. Счётчик времени и чистоты здесь — твоя самопроверка.")
        ]),
        .init(id: 5, title: "Аккорд E (мажор)", tasks: [
            info("5-1", "Чем E отличается от Em", "В E третья струна зажимается на первом ладу: вместо G звучит G#. Остальные ноты — E и B."),
            chord("5-2", "Поставь E", "Сыграй E major. Микрофон ищет E, G# и B.", pitches: [4, 8, 11], hint: "Добавь палец на третью струну, первый лад."),
            chord("5-3", "Сравни Em и E", "Сначала сыграй Em, затем E. Главное отличие — G в Em и G# в E.", pitches: [4, 8, 11], hint: "Проверь, что третья струна зажата на первом ладу."),
            selfCheck("5-4", "Смена Em → E", "Переключись между Em и E десять раз. Меняется положение одного пальца."),
            selfCheck("5-5", "Смена Am → E", "Переключись между Am и E десять раз. После выполнения нажми «Готово»."),
            beat("5-6", "Цепочка Am–E–Em", "Сыграй Am, затем E, затем Em. Держи каждый аккорд четыре доли под метроном 60 BPM.", count: 12, bpm: 60)
        ]),
        .init(id: 6, title: "Аккорд A (мажор)", tasks: [
            info("6-1", "Форма A", "В A major звучат ноты A, C# и E. Обычно играют пять струн, начиная с пятой."),
            chord("6-2", "Поставь A", "Сыграй A major. Микрофон ищет A, C# и E.", pitches: [9, 1, 4], hint: "Следи, чтобы вторая струна не заглушалась соседними пальцами."),
            chord("6-3", "Смена E → A", "Сыграй E, затем переставь пальцы и сыграй A.", pitches: [9, 1, 4], hint: "Начинай с формы E и перенеси её на одну струну ниже."),
            chord("6-4", "Смена Am → A", "Переключись с Am на A major. Отличается одна нота: C становится C#.", pitches: [9, 1, 4], hint: "Подними или переставь палец так, чтобы C# звучала чисто."),
            beat("6-5", "Цепочка E–A–Am", "Играй E, A и Am по четыре доли на каждый аккорд. Метроном — 60 BPM.", count: 12, bpm: 60),
            selfCheck("6-6", "E–A–Am–Em по команде", "Поставь по очереди E, A, Am и Em. На каждый аккорд отведи до трёх секунд. Повтори цикл дважды.")
        ]),
        .init(id: 7, title: "Аккорд D", tasks: [
            info("7-1", "Форма D", "В D major звучат ноты D, F# и A. Играй четыре тонкие струны, не задевая шестую и пятую."),
            chord("7-2", "Поставь D", "Сыграй D major. Микрофон ищет D, F# и A.", pitches: [2, 6, 9], hint: "Начинай движение правой руки с четвёртой струны."),
            chord("7-3", "Проверка басовых струн", "Сыграй D, начиная с четвёртой струны. Не проводи медиатором по пятой и шестой.", pitches: [2, 6, 9], hint: "Положи большой палец правой руки рядом с шестой струной, чтобы контролировать движение."),
            selfCheck("7-4", "Смена A → D", "Переключись между A и D десять раз, стараясь не задевать лишние струны."),
            selfCheck("7-5", "Смена Em → D", "Переключись между Em и D десять раз. После выполнения нажми «Готово»."),
            beat("7-6", "Цепочка Em–A–D", "Играй Em, A и D по четыре доли. Метроном — 60 BPM.", count: 12, bpm: 60)
        ]),
        .init(id: 8, title: "Первый бой", tasks: [
            info("8-1", "Удар вниз", "Начни с ровных ударов вниз по Em. Считай четыре доли в каждом такте."),
            beat("8-2", "Удары вниз на долю", "Играй Em ударами вниз, по одному на каждую долю. Метроном — 60 BPM.", count: 8, bpm: 60),
            beat("8-3", "Вниз-вверх", "Чередуй движения вниз и вверх: «раз-и, два-и». Метроном — 60 BPM.", count: 8, bpm: 60),
            info("8-4", "Бой «четвёрка»", "Рисунок: вниз, вниз-вверх, вверх-вниз-вверх. Сначала отработай движение на приглушённых струнах."),
            beat("8-5", "Бой «четвёрка» на Em", "Сыграй бой на Em восемь тактов под метроном 60 BPM.", count: 32, bpm: 60),
            beat("8-6", "Бой на двух аккордах", "Чередуй Em и Am, меняя аккорд каждые два такта. Начни с 60 BPM.", count: 32, bpm: 60),
            beat("8-7", "Ускорение до 80 BPM", "Повтори ровный бой на Em при 80 BPM.", count: 16, bpm: 80)
        ]),
        .init(id: 9, title: "Первая песня", tasks: [
            info("9-1", "Схема куплета", "Куплет: Am–E–Am–E. Каждый аккорд держи четыре доли."),
            listen("9-2", "Послушай аккорды", "Послушай последовательность аккордов и запомни её движение.", midi: [45, 52, 57, 61, 40, 47, 52, 56]),
            beat("9-3", "Аккорды без боя", "Сыграй Am–E–Am–E, удерживая каждый аккорд четыре доли. Метроном — 60 BPM.", count: 16, bpm: 60),
            beat("9-4", "Добавь бой", "Сыграй схему куплета боем «четвёрка».", count: 16, bpm: 60),
            beat("9-5", "Под метроном 70 BPM", "Сыграй 16 тактов без остановки под метроном 70 BPM.", count: 32, bpm: 70),
            info("9-6", "Проигрыш", "Отработай вступление из знакомых аккордов, оставляя короткие паузы между фразами."),
            info("9-7", "Куплет и припев", "Куплет: Am–E–Am–E. Припев: Em–A–D–Em. Соедини части без остановки.")
        ]),
        .init(id: 10, title: "Босс: мини-выступление", tasks: [
            .init(id: "10-1", kind: .info, title: "Финальное испытание", text: "Пройди все этапы мини-выступления. Цель — набрать не менее 70%.", icon: "crown.fill"),
            play("10-2", "Настрой гитару", "Проверь строй открытых струн E2, A2, D3, G3, B3, E4.", notes: ["E2", "A2", "D3", "G3", "B3", "E4"], hint: "Используй тюнер и проверь каждую струну."),
            selfCheck("10-3", "Разминка Em ↔ Am", "Сделай двадцать смен Em ↔ Am под счёт 60 BPM."),
            chord("10-4", "Аккорд E", "Поставь E major. Микрофон ищет E, G# и B.", pitches: [4, 8, 11]),
            chord("10-5", "Аккорд A", "Поставь A major. Микрофон ищет A, C# и E.", pitches: [9, 1, 4]),
            chord("10-6", "Аккорд D", "Поставь D major. Микрофон ищет D, F# и A.", pitches: [2, 6, 9]),
            chord("10-7", "Аккорд Em", "Поставь Em. Микрофон ищет E, G и B.", pitches: [4, 7, 11]),
            chord("10-8", "Аккорд Am", "Поставь Am. Микрофон ищет A, C и E.", pitches: [9, 0, 4]),
            beat("10-9", "Куплет и припев", "Сыграй куплет Am–E–Am–E, затем припев Em–A–D–Em при 70 BPM.", count: 32, bpm: 70),
            selfCheck("10-10", "Вся песня без остановок", "Сыграй куплет и припев подряд. После выступления нажми «Готово» для завершения босса.")
        ], isBoss: true)
    ]

    private static func generatedWorld(_ world: Int) -> [AcademyLesson] {
        let topics: [(String, String, [String], [Int], [Int])] = {
            switch world {
            case 2:
                return [
                    ("Em, Am и E", "Собери знакомые аккорды и услышь разницу между минорным и мажорным звучанием.", ["E2", "G2", "B2"], [4, 7, 11], [40, 47, 52]),
                    ("Аккорд A", "Разбери ноты A, C# и E и потренируй чистое звучание.", ["A2", "C#3", "E3"], [9, 1, 4], [45, 49, 52]),
                    ("Аккорд D", "Научись брать D и контролировать, какие струны звучат.", ["D3", "F#3", "A3"], [2, 6, 9], [50, 54, 57]),
                    ("Аккорд C", "Познакомься с C major и его тремя нотами.", ["C3", "E3", "G3"], [0, 4, 7], [48, 52, 55]),
                    ("Аккорд G", "Собери G major и проверь каждую звучащую струну.", ["G2", "B2", "D3"], [7, 11, 2], [43, 47, 50])
                ]
            case 3:
                return [
                    ("Ноты шестой струны", "Найди E, F, F#, G и A на шестой струне.", ["E2", "F2", "G2"], [4, 5, 7], [40, 41, 43]),
                    ("Ноты пятой струны", "Изучи открытые и прижатые ноты пятой струны.", ["A2", "B2", "C3"], [9, 11, 0], [45, 47, 48]),
                    ("Ноты четвёртой струны", "Повтори ноты D, E и F на четвёртой струне.", ["D3", "E3", "F3"], [2, 4, 5], [50, 52, 53]),
                    ("Ноты третьей струны", "Найди G, A и B на третьей струне.", ["G3", "A3", "B3"], [7, 9, 11], [55, 57, 59]),
                    ("Ноты тонких струн", "Сравни ноты второй и первой струн.", ["B3", "D4", "E4"], [11, 2, 4], [59, 62, 64])
                ]
            case 4:
                return [
                    ("Ровный пульс", "Сохраняй одинаковые промежутки между ударами.", ["E2"], [4], [40]),
                    ("Размер 4/4", "Считай четыре доли в каждом такте.", ["A2"], [9], [45]),
                    ("Удары вниз", "Играй ровные удары вниз под метроном.", ["E2", "E2"], [4], [40, 40]),
                    ("Вниз и вверх", "Чередуй движения вниз и вверх, не ускоряясь.", ["A2", "A2"], [9], [45, 45]),
                    ("Акценты", "Выделяй первую долю такта и сохраняй остальные ровными.", ["D3"], [2], [50])
                ]
            default:
                return [
                    ("Аккордовая последовательность", "Соедини знакомые аккорды в короткую музыкальную фразу.", ["A2", "E3", "A3"], [9, 4, 9], [45, 52, 57]),
                    ("Переходы без пауз", "Подготовь следующий аккорд заранее, чтобы музыка не останавливалась.", ["E2", "G2", "B2"], [4, 7, 11], [40, 47, 52]),
                    ("Куплет", "Собери повторяющуюся последовательность и держи ровный темп.", ["A2", "E3"], [9, 4], [45, 52]),
                    ("Припев", "Сделай звучание увереннее, сохраняя ритм.", ["G2", "D3"], [7, 2], [43, 50]),
                    ("Полная форма", "Соедини вступление, куплет и припев в одну композицию.", ["E2", "A2", "D3"], [4, 9, 2], [40, 45, 50])
                ]
            }
        }()

        let lessonTitles: [String] = {
            switch world {
            case 2: return ["Em и Am", "Мажор и минор", "Аккорд A", "Аккорд D", "Аккорды C и G", "Чистая постановка", "Смена аккордов", "Первые цепочки", "Аккордовый разбор"]
            case 3: return ["Открытые струны", "Шестая струна", "Пятая струна", "Четвёртая струна", "Третья струна", "Тонкие струны", "Диезы и бемоли", "Октавы", "Найди ноту"]
            case 4: return ["Пульс и счёт", "Размер 4/4", "Удары вниз", "Вниз и вверх", "Акценты", "Бой на Em", "Бой на Am", "Смена под метроном", "Собственный ритм"]
            default: return ["Последовательности", "Плавные переходы", "Вступление", "Куплет", "Припев", "Динамика", "Соединяем части", "Репетиция", "Подготовка к выступлению"]
            }
        }()

        var result: [AcademyLesson] = []
        for index in 0..<9 {
            let topic = topics[index % topics.count]
            let lessonNumber = index + 1
            let intro = info("\(world)-\(lessonNumber)-1", topic.0, topic.1)
            let listening = listen("\(world)-\(lessonNumber)-2", "Послушай пример", "Прослушай ноты и запомни их звучание.", midi: topic.4)
            let practice: AcademyTask
            if world == 2 {
                practice = chord("\(world)-\(lessonNumber)-3", "Проверь аккорд", "Сыграй аккорд и проверь, слышны ли его основные ноты.", pitches: topic.3, hint: "Сыграй струны вместе, не приглушая соседние.")
            } else {
                practice = play("\(world)-\(lessonNumber)-3", "Сыграй ноты", "Сыграй ноты по очереди и дождись, пока микрофон их распознает.", notes: topic.2, hint: "Играй по одной ноте и дай каждой прозвучать.")
            }
            let rhythm = beat("\(world)-\(lessonNumber)-4", "Практика под метроном", "Сохраняй ровный пульс до конца упражнения.", count: 8, bpm: 60 + (index % 3) * 5, hint: "Считай вслух и не ускоряйся.")
            let quiz = question("\(world)-\(lessonNumber)-5", "Проверь себя", topic.1,
                                choices: [topic.0, "Случайный звук", "Пауза"], correct: 0)
            result.append(AcademyLesson(id: lessonNumber, title: lessonTitles[index],
                                        tasks: [intro, listening, practice, rhythm, quiz]))
        }

        let finalTopic = topics[0]
        let bossTasks: [AcademyTask] = [
            info("\(world)-10-1", "Финальное испытание", "Пройди задания мира и покажи, что освоил основные навыки.", icon: "crown.fill"),
            listen("\(world)-10-2", "Узнай звучание", "Прослушай пример перед исполнением.", midi: finalTopic.4),
            play("\(world)-10-3", "Сыграй контрольные ноты", "Сыграй ноты из этого мира по очереди.", notes: finalTopic.2, hint: "Не торопись: дождись распознавания каждой ноты."),
            chord("\(world)-10-4", "Проверь гармонию", "Сыграй аккорд и проверь основные ноты.", pitches: finalTopic.3, hint: "Проверь, что струны не заглушают друг друга."),
            beat("\(world)-10-5", "Исполни под метроном", "Сохраняй темп на протяжении упражнения.", count: 16, bpm: 70),
            selfCheck("\(world)-10-6", "Заверши выступление", "Повтори главное упражнение мира и нажми «Готово».")
        ]
        result.append(AcademyLesson(id: 10, title: "Босс: итоговое испытание", tasks: bossTasks, isBoss: true))
        return result
    }

    static func lessons(for world: Int) -> [AcademyLesson] {
        switch world {
        case 1: return worldOne
        case 2, 3, 4, 5: return generatedWorld(world)
        default: return worldOne
        }
    }
}

struct AcademyView: View {
    @StateObject private var game = GameStore.shared
    @State private var selectedWorld: Int? = nil
    @State private var selectedLevel: Int? = nil
    @State private var showSecret = false

    private func completed(_ world: Int) -> Int {
        (1...10).filter { game.completedLevels.contains("\(world)-\($0)") }.count
    }
    private func currentLevel(_ world: Int) -> Int { min(10, max(1, completed(world) + 1)) }
    private func unlocked(_ world: Int) -> Bool {
        world == 1 || (1...10).allSatisfy { game.completedLevels.contains("\(world-1)-\($0)") }
    }
    private var accent: Color {
        guard let w = selectedWorld else { return AppPalette.ice }
        return [AppPalette.sage, AppPalette.ice, .orange, .purple, .pink][w-1]
    }

    var body: some View {
        Group {
            if let world = selectedWorld, let level = selectedLevel {
                LessonView(world: world, level: level, onBack: { selectedLevel = nil })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if let world = selectedWorld, showSecret {
                SecretRoomView(world: world, onBack: { showSecret = false })
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else if let world = selectedWorld {
                worldPath(world)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                worldSelection
            }
        }
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: selectedWorld)
        .animation(.spring(response: 0.36, dampingFraction: 0.86), value: selectedLevel)
    }

    private var worldSelection: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("TONE GLASS ACADEMY").font(.caption2.bold()).tracking(2).foregroundStyle(AppPalette.ice)
                        Text("Академия").font(.largeTitle.bold())
                        Text("5 миров · 50 уроков").font(.caption).foregroundStyle(Color.primary.opacity(0.58))
                    }
                    Spacer()
                    VStack(spacing: 4) {
                        Label("\(game.stars)", systemImage: "star.fill").foregroundStyle(.yellow)
                        Label("\(game.streakDays) дн.", systemImage: "flame.fill").font(.caption2).foregroundStyle(.orange)
                    }
                }
                ForEach(1...5, id: \.self) { world in
                    let done = completed(world)
                    let open = unlocked(world)
                    Button {
                        guard open else { return }
                        selectedWorld = world
                    } label: {
                        HStack(spacing: 14) {
                            IslandArtwork(world: world-1).frame(width: 112, height: 100)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("МИР \(world)").font(.caption2.bold()).tracking(1.3).foregroundStyle(worldColor(world))
                                Text(worlds[world-1]).font(.headline).foregroundStyle(Color.primary)
                                Text("\(done)/10 уроков").font(.caption).foregroundStyle(Color.primary.opacity(0.58))
                                ProgressView(value: Double(done), total: 10).tint(worldColor(world))
                                if !open { Text("Заверши предыдущий мир, чтобы открыть этот").font(.caption2).foregroundStyle(.secondary) }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: open ? (done == 10 ? "checkmark.seal.fill" : "chevron.right") : "lock.fill")
                                .foregroundStyle(open ? worldColor(world) : .secondary)
                        }
                        .padding(12).glassCard().opacity(open ? 1 : 0.68)
                    }
                    .buttonStyle(.plain).disabled(!open)
                }
            }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 24)
        }
    }

    private func worldColor(_ world: Int) -> Color {
        [AppPalette.sage, AppPalette.ice, .orange, .purple, .pink][world-1]
    }

    @ViewBuilder private func worldPath(_ world: Int) -> some View {
        let count = completed(world)
        let current = currentLevel(world)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button { selectedWorld = nil } label: { Label("Академия", systemImage: "chevron.left") }
                    Spacer()
                    Text("Мир \(world) из 5").font(.caption).foregroundStyle(.secondary)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(worlds[world-1]).font(.title2.bold())
                        Text("\(count)/10 уроков · Серия \(game.streakDays) дн.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label("\(game.stars)", systemImage: "star.fill").foregroundStyle(.yellow)
                }
                ProgressView(value: Double(count), total: 10).tint(worldColor(world))
                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 0) {
                            ForEach((1...10).reversed(), id: \.self) { level in
                                let done = game.completedLevels.contains("\(world)-\(level)")
                                let partial = game.partialLevels.contains("\(world)-\(level)")
                                let open = level <= current || done
                                let isBoss = level == 10
                                let nodeSize: CGFloat = isBoss ? 100 : 82

                                VStack(spacing: 0) {
                                    HStack {
                                        if level.isMultiple(of: 2) { Spacer(minLength: 0) }
                                        VStack(spacing: 8) {
                                            Button {
                                                guard open else { return }
                                                selectedLevel = level
                                            } label: {
                                                ZStack {
                                                    if isBoss {
                                                        Circle()
                                                            .fill(worldColor(world).opacity(0.24))
                                                            .frame(width: 132, height: 132)
                                                            .blur(radius: 22)
                                                        Circle()
                                                            .stroke(worldColor(world).opacity(0.48), lineWidth: 3)
                                                            .frame(width: 116, height: 116)
                                                            .blur(radius: 8)
                                                    }
                                                    Circle()
                                                        .fill(
                                                            isBoss
                                                            ? LinearGradient(colors: [worldColor(world).opacity(0.48), worldColor(world).opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                                            : LinearGradient(colors: [done ? worldColor(world).opacity(0.34) : partial ? Color.orange.opacity(0.22) : open ? worldColor(world).opacity(0.18) : Color.gray.opacity(0.10), done ? worldColor(world).opacity(0.18) : Color.clear], startPoint: .topLeading, endPoint: .bottomTrailing)
                                                        )
                                                        .frame(width: nodeSize, height: nodeSize)
                                                    Circle()
                                                        .stroke(
                                                            isBoss ? worldColor(world) : done ? worldColor(world) : partial ? .orange : open ? worldColor(world) : Color.gray.opacity(0.30),
                                                            style: StrokeStyle(lineWidth: isBoss ? 3.5 : 2.5, dash: done || isBoss ? [] : [5, 4])
                                                        )
                                                        .frame(width: nodeSize, height: nodeSize)
                                                    if isBoss {
                                                        Image(systemName: "crown.fill")
                                                            .font(.system(size: 32, weight: .bold))
                                                            .foregroundStyle(worldColor(world))
                                                            .shadow(color: worldColor(world).opacity(0.75), radius: 10)
                                                    } else {
                                                        Image(systemName: done ? "checkmark" : partial ? "arrow.clockwise" : open ? "play.fill" : "lock.fill")
                                                            .font(.system(size: 25, weight: .bold))
                                                            .foregroundStyle(done || open ? worldColor(world) : .secondary)
                                                    }
                                                }
                                                .frame(width: isBoss ? 140 : 112, height: isBoss ? 140 : 112)
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                            .disabled(!open)
                                            Text(isBoss ? "БОСС" : "Урок \(level)")
                                                .font(.caption.bold())
                                                .foregroundStyle(open || isBoss ? Color.primary : .secondary)
                                            if done {
                                                HStack(spacing: 2) {
                                                    ForEach(0..<(game.academyLessonStars["\(world)-\(level)"] ?? 3), id: \.self) { _ in
                                                        Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(.yellow)
                                                    }
                                                }
                                            } else if level == current {
                                                Text("НАЧАТЬ").font(.caption2.bold()).foregroundStyle(worldColor(world))
                                            }
                                        }
                                        .frame(width: 170)
                                        .offset(x: level.isMultiple(of: 2) ? -24 : 24)
                                        if !level.isMultiple(of: 2) { Spacer(minLength: 0) }
                                    }
                                    .frame(height: isBoss ? 164 : 136)

                                    if level > 1 {
                                        Capsule()
                                            .stroke(
                                                level - 1 < current ? worldColor(world).opacity(0.82) : Color.gray.opacity(0.38),
                                                style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 7])
                                            )
                                            .frame(width: 94, height: 3)
                                            .rotationEffect(.degrees(level.isMultiple(of: 2) ? -34 : 34))
                                            .frame(height: 34)
                                    }
                                }
                                .id(level)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                    }
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                            proxy.scrollTo(current, anchor: .bottom)
                        }
                    }
                    .onChange(of: current) { value in
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(value, anchor: .bottom)
                        }
                    }
                }
                .frame(height: 510)
                if count == 10 {
                    Button { showSecret = true } label: {
                        Label("Секретное испытание", systemImage: "door.left.hand.open").frame(maxWidth: .infinity).padding(14)
                    }.buttonStyle(.borderedProminent).tint(worldColor(world))
                }
            }.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 24)
        }
    }
}

struct LessonView: View {
    let world: Int
    let level: Int
    let onBack: () -> Void
    @StateObject private var game = GameStore.shared
    @StateObject private var tuner = TunerEngine()
    @StateObject private var sound = ToneSynth()
    @StateObject private var chordRecognizer = ChordRecognitionEngine()
    @State private var taskIndex = 0
    @State private var attempts = 0
    @State private var totalMistakes = 0
    @State private var capturedNotes: [String] = []
    @State private var checked = false
    @State private var success = false
    @State private var finished = false
    @State private var partial = false
    @State private var beatCount = 0
    @State private var micWasLoud = false
    @State private var showHint = false
    @State private var bossRetryMessage = ""

    private var lesson: AcademyLesson { AcademyContent.lessons(for: world)[max(0, min(9, level-1))] }
    private var task: AcademyTask { lesson.tasks[taskIndex] }
    private var isBoss: Bool { lesson.isBoss }
    private var taskProgress: Double { Double(taskIndex) / Double(max(1,lesson.tasks.count)) }
    private let rhythmTimer = Timer.publish(every: 0.02, on: .main, in: .common).autoconnect()
    @State private var nextRhythmTick = Date.distantPast
    private let micTimer = Timer.publish(every: 0.06, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button(action: leaveLesson) { Label("Назад",systemImage:"chevron.left") }
                Spacer()
                Text("\(level). \(lesson.title)").font(.caption.bold()).lineLimit(1)
            }.padding(.horizontal,18).padding(.top,10)
            ProgressView(value: taskProgress).tint(AppPalette.sage).padding(.horizontal,18)
            HStack { Text("Задание \(taskIndex+1) из \(lesson.tasks.count)").font(.caption.bold()); Spacer(); if isBoss { Label("БОСС",systemImage:"crown.fill").font(.caption2.bold()).foregroundStyle(.yellow) } }
                .padding(.horizontal,20)
            if !bossRetryMessage.isEmpty {
                Text(bossRetryMessage).font(.caption.bold()).foregroundStyle(.orange).multilineTextAlignment(.center).padding(.horizontal,22)
            }

            Spacer(minLength: 4)
            Image(systemName: task.icon).font(.system(size:54,weight:.light)).foregroundStyle(AppPalette.ice).padding(.bottom,4)
            Text(task.title).font(.title2.bold()).multilineTextAlignment(.center).padding(.horizontal,22)
            Text(task.text).font(.body).multilineTextAlignment(.center).foregroundStyle(Color.primary.opacity(0.72)).padding(.horizontal,24)

            if let placeholder = task.imagePlaceholder {
                VStack(spacing:7) {
                    Image(systemName:"photo").font(.title2).foregroundStyle(.secondary)
                    Text(placeholder).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }.frame(maxWidth:.infinity).frame(height:112).overlay(RoundedRectangle(cornerRadius:14).stroke(Color.secondary.opacity(0.35),style:StrokeStyle(lineWidth:1,dash:[6,4]))).padding(.horizontal,22)
            }

            if task.kind == .question {
                VStack(spacing:9) {
                    ForEach(task.choices.indices,id:\.self) { index in
                        Button { if !checked { checked = true; success = index == task.correctChoice } } label: {
                            HStack { Text(task.choices[index]).multilineTextAlignment(.leading); Spacer(); if checked && index == task.correctChoice { Image(systemName:"checkmark.circle.fill").foregroundStyle(AppPalette.sage) } }
                                .frame(maxWidth:.infinity).padding(14).background(.white.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
                                .overlay(RoundedRectangle(cornerRadius:14).stroke(checked && index == task.correctChoice ? AppPalette.sage : .white.opacity(0.08),lineWidth:1))
                        }.buttonStyle(.plain).disabled(checked)
                    }
                }.padding(.horizontal,22)
                if checked { Text(success ? "Верно!" : "Правильный ответ: \(task.choices[task.correctChoice])").font(.subheadline.bold()).foregroundStyle(success ? AppPalette.sage : .orange) }
            }

            if task.kind == .listen {
                Button { playReference() } label: { Label("Послушать ещё раз",systemImage:"play.fill").frame(maxWidth:.infinity).padding(13) }.buttonStyle(.bordered).tint(AppPalette.ice).padding(.horizontal,24)
            }

            if task.kind == .chord {
                VStack(spacing: 9) {
                    Text(chordRecognizer.notes.isEmpty ? "Ожидаю аккорд…" : "Слышны ноты: " + chordRecognizer.notes.map { pitchNames[$0] }.joined(separator: " · "))
                        .font(.caption.bold()).foregroundStyle(chordRecognizer.notes.isEmpty ? .secondary : AppPalette.sage)
                    Text("Нужно услышать: " + task.chordPitchClasses.map { pitchNames[$0] }.joined(separator: " · "))
                        .font(.caption2).foregroundStyle(.secondary)
                    if let error = chordRecognizer.errorMessage { Text(error).font(.caption2).foregroundStyle(.red) }
                    Button {
                        if chordRecognizer.isRunning { chordRecognizer.stop() }
                        else { chordRecognizer.start() }
                    } label: {
                        Label(chordRecognizer.isRunning ? "Остановить микрофон" : "Проверить аккорд", systemImage: chordRecognizer.isRunning ? "stop.fill" : "mic.fill")
                            .frame(maxWidth: .infinity).padding(12)
                    }.buttonStyle(.bordered).tint(AppPalette.sage)
                    if checked { Text(success ? "Аккорд распознан!" : "Попробуй ещё раз").font(.subheadline.bold()).foregroundStyle(success ? AppPalette.sage : .orange) }
                    if showHint { Text(task.hint).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                }.padding(.horizontal, 24)
            }

            if task.kind == .play || task.kind == .beat {
                VStack(spacing:9) {
                    HStack(spacing:5) {
                        ForEach(0..<18,id:\.self) { i in Capsule().fill(tuner.inputLevel > Double(i)/20 ? AppPalette.sage : Color.secondary.opacity(0.22)).frame(width:5,height:CGFloat(8 + (i % 4) * 5)) }
                    }.frame(height:30)
                    Text(tuner.detectedNote.isEmpty ? "Ожидаю звук гитары…" : "Слышно: \(tuner.detectedNote)").font(.caption.bold()).foregroundStyle(tuner.detectedNote.isEmpty ? .secondary : AppPalette.sage)
                    if world == 1 && task.id == "5-3" { TuningMeter(cents: tuner.cents, note: tuner.detectedNote.isEmpty ? "—" : tuner.detectedNote, status: tuner.statusText).frame(height:130) }
                    if task.kind == .play && !task.expectedNotes.isEmpty {
                        Text("Ноты: \(capturedNotes.joined(separator:" · ")) / \(task.expectedNotes.joined(separator:" · "))").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                    if task.kind == .beat {
                        Text("Темп: \(task.bpm) BPM · Удары: \(beatCount)/\(task.beatCount)")
                            .font(.caption.bold()).foregroundStyle(AppPalette.ice)
                    }
                    if let error = tuner.errorMessage { Text(error).font(.caption2).foregroundStyle(.red).multilineTextAlignment(.center) }
                    Button { if tuner.isRunning { tuner.stop() } else { startMic() } } label: {
                        Label(tuner.isRunning ? "Остановить микрофон" : "Включить микрофон",systemImage:tuner.isRunning ? "stop.fill" : "mic.fill").frame(maxWidth:.infinity).padding(12)
                    }.buttonStyle(.bordered).tint(AppPalette.sage)
                    if checked { Text(success ? "Получилось!" : "Попробуй ещё раз").font(.subheadline.bold()).foregroundStyle(success ? AppPalette.sage : .orange) }
                    if showHint { Text(task.hint).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center) }
                }.padding(.horizontal,24)
            }

            Spacer(minLength:4)
            if task.kind == .info {
                primaryButton("Далее") { advance() }
            } else if task.kind == .listen {
                primaryButton("Понял") { advance() }
            } else if task.kind == .question {
                primaryButton("Далее") { advance() }.disabled(!checked)
            } else if task.kind == .selfCheck {
                primaryButton(checked ? "Далее" : "Готово") {
                    if checked { advance() } else { checked = true; success = true }
                }
            } else {
                if task.kind == .beat {
                    primaryButton("Начать ритм") { startBeat() }.disabled(tuner.isRunning)
                }
                primaryButton(checked ? "Далее" : "Проверить") {
                    if checked { advance() } else { validateAttempt() }
                }.disabled(!checked && ((task.kind == .play && capturedNotes.isEmpty) || (task.kind == .chord && chordRecognizer.notes.isEmpty)))
                if attempts >= 3 && !checked {
                    Button("Пропустить задание") { advance() }.buttonStyle(.bordered)
                }
                if !task.hint.isEmpty && attempts > 0 {
                    Button(showHint ? "Скрыть подсказку" : "Подсказка") { showHint.toggle() }.font(.caption)
                }
            }
            Button("Не могу сейчас играть") { markPartial() }.font(.caption).foregroundStyle(.secondary).padding(.bottom,12)
        }
        .onAppear { if task.kind == .listen { playReference() } }
        .onReceive(tuner.$detectedNote) { note in
            guard !note.isEmpty, task.kind == .play, !capturedNotes.contains(note) else { return }
            if task.expectedNotes.isEmpty || task.expectedNotes.contains(note) { capturedNotes.append(note) }
        }
        .onReceive(micTimer) { _ in
            guard task.kind == .beat, tuner.isRunning else { return }
            let loud = tuner.inputLevel > 0.16
            if loud && !micWasLoud { beatCount = min(task.beatCount, beatCount + 1) }
            micWasLoud = loud
        }
        .onReceive(rhythmTimer) { now in
            guard task.kind == .beat, tuner.isRunning, beatCount < task.beatCount, now >= nextRhythmTick else { return }
            sound.click(accent: beatCount == 0, kind:"Клик", volume:0.65)
            nextRhythmTick = now.addingTimeInterval(60.0 / Double(max(1, task.bpm)))
        }
        .onDisappear { tuner.stop(); chordRecognizer.stop() }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action:action) { Text(title).font(.headline).frame(maxWidth:.infinity).padding(14) }
            .buttonStyle(.borderedProminent).tint(AppPalette.sage).padding(.horizontal,22)
    }

    private func startMic() {
        capturedNotes=[]; beatCount=0; micWasLoud=false
        tuner.chromaticMode = true
        tuner.start()
    }

    private func startBeat() {
        beatCount=0; micWasLoud=false
        nextRhythmTick = Date().addingTimeInterval(60.0 / Double(max(1, task.bpm)))
        tuner.chromaticMode=true; tuner.start()
    }

    private func playReference() {
        for (index,midi) in task.referenceMIDIs.enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now()+Double(index)*0.9) { sound.playNote(midi:midi,volume:0.72) }
        }
    }

    private func validateAttempt() {
        if task.kind == .chord {
            let detected = Set(chordRecognizer.notes)
            success = Set(task.chordPitchClasses).isSubset(of: detected)
            if success { chordRecognizer.stop() }
        } else if task.kind == .beat {
            success = beatCount >= max(1,task.beatCount-2)
        } else if task.expectedNotes.isEmpty {
            success = !tuner.detectedNote.isEmpty
        } else {
            success = capturedNotes == task.expectedNotes
            if let tolerance = task.centsTolerance { success = success && abs(tuner.cents) <= tolerance }
        }
        checked = success
        if !success { attempts += 1; totalMistakes += 1; showHint = attempts >= 2 }
        if success { tuner.stop() }
    }

    private func advance() {
        tuner.stop()
        chordRecognizer.stop()
        if taskIndex < lesson.tasks.count-1 {
            taskIndex += 1; attempts=0; capturedNotes=[]; checked=false; success=false; beatCount=0; showHint=false
            if lesson.tasks[taskIndex].kind == .listen { playReference() }
        } else {
            let score = max(0, 100 - totalMistakes * 10)
            if isBoss && score < 70 {
                bossRetryMessage = "Результат: \(score)%. Для прохождения нужно не меньше 70%. Попробуй босс ещё раз."
                taskIndex = 0
                attempts = 0
                totalMistakes = 0
                capturedNotes = []
                checked = false
                success = false
                beatCount = 0
                showHint = false
                return
            }
            let earned = isBoss ? (score >= 90 ? 3 : 2) : 3
            game.completeAcademyLesson(world:world,level:level,stars:earned)
            finished=true
            onBack()
        }
    }

    private func leaveLesson() { tuner.stop(); chordRecognizer.stop(); onBack() }
    private func markPartial() { game.markPartial(world:world,level:level); tuner.stop(); chordRecognizer.stop(); onBack() }
}

struct SecretRoomView: View {
    let world:Int; let onBack:()->Void
    @StateObject private var game=GameStore.shared
    @State private var answer=0
    @State private var feedback=""
    private var prompt:String {
        ["Какая нота звучит на открытой шестой струне?","Какие ноты образуют C major?","Что означает BPM?","Сколько полутонов в октаве?","Что означает цифра 0 в табулатуре?"][world-1]
    }
    private var choices:[[String]] { [
        ["E","A","G"], ["C–E–G","C–D–G","C–F–A"], ["Темп","Громкость","Тональность"], ["7","10","12"], ["Открытая струна","Пауза","Десятый лад"]
    ] }
    private var correct:Int { [0,0,0,2,0][world-1] }
    var body: some View {
        VStack(spacing:18) {
            HStack { Button(action:onBack) { Label("Назад",systemImage:"chevron.left") }; Spacer(); Label("\(game.stars)",systemImage:"star.fill") }
            Spacer()
            Image(systemName:"sparkles.rectangle.stack.fill").font(.system(size:65)).foregroundStyle(AppPalette.ice)
            Text("Секретная локация").font(.largeTitle.bold())
            Text("Тайная музыкальная комната мира «\(worlds[world-1])».").multilineTextAlignment(.center).foregroundStyle(Color.primary.opacity(0.65))
            VStack(spacing:12) {
                Text("Бонусное испытание").font(.headline)
                Text(prompt).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
                if game.completedSecretChallenges.contains(world) {
                    Label("Испытание пройдено",systemImage:"checkmark.seal.fill").foregroundStyle(AppPalette.sage)
                    Text("Награда получена: +75 XP · +10 ⭐").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                } else {
                    ForEach(0..<3,id:\.self) { i in
                        Button { answer=i } label: { Text(choices[world-1][i]).frame(maxWidth:.infinity).padding(11).background(answer==i ? AppPalette.ice.opacity(0.2):.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10)) }.buttonStyle(.plain)
                    }
                    if !feedback.isEmpty { Text(feedback).font(.caption).foregroundStyle(feedback.hasPrefix("Верно") ? AppPalette.sage:.orange) }
                    Button("Проверить и получить награду") {
                        if answer==correct { _=game.claimSecretReward(world:world); feedback="Верно! Награда добавлена в профиль." }
                        else { feedback="Не совсем. Попробуй ещё раз." }
                    }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                }
            }.padding(18).glassCard()
            Spacer()
        }.padding(20)
    }
}

// MARK: - Fretboard, tabs, capo, intervals, scales, progression

struct FretVisualizerView: View {
    @StateObject private var game = GameStore.shared
    @State private var tuningName = "Standard"
    @State private var showAddTuning = false
    @State private var showTuningError = false
    @State private var newTuningName = "Мой строй"
    @State private var newTuningNotes = "E2 A2 D3 G3 B3 E4"
    @State private var tuningErrorMessage = "Проверь название и количество нот."
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @AppStorage("ToneGlass.LeftHanded") private var leftHanded = false

    private let pitchColors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .indigo, .purple, .pink, .teal, .brown]
    private let builtInTunings: [String: [String]] = [
        "Standard": ["E2", "A2", "D3", "G3", "B3", "E4"],
        "Drop D": ["D2", "A2", "D3", "G3", "B3", "E4"],
        "Drop C": ["C2", "G2", "C3", "F3", "A3", "D4"],
        "D Standard": ["D2", "G2", "C3", "F3", "A3", "D4"],
        "Open G": ["D2", "G2", "D3", "G3", "B3", "D4"],
        "Open D": ["D2", "A2", "D3", "F#3", "A3", "D4"],
        "Half-step Down": ["Eb2", "Ab2", "Db3", "Gb3", "Bb3", "Eb4"],
        "7 String Standard": ["B1", "E2", "A2", "D3", "G3", "B3", "E4"],
        "7 String Drop A": ["A1", "E2", "A2", "D3", "G3", "B3", "E4"],
        "7 String Drop G": ["G1", "D2", "G2", "C3", "F3", "A3", "D4"],
        "7 String A Standard": ["A1", "D2", "G2", "C3", "F3", "A3", "D4"],
        "8 String Standard": ["F#1", "B1", "E2", "A2", "D3", "G3", "B3", "E4"],
        "8 String Drop E": ["E1", "B1", "E2", "A2", "D3", "G3", "B3", "E4"],
        "8 String Drop D": ["D1", "A1", "D2", "G2", "C3", "F3", "A3", "D4"],
        "9 String Standard": ["C#1", "F#1", "B1", "E2", "A2", "D3", "G3", "B3", "E4"],
        "9 String Drop B": ["B0", "F#1", "B1", "E2", "A2", "D3", "G3", "B3", "E4"]
    ]

    private var standardMIDIs: [Int] {
        GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount)
    }
    private var tuningOptions: [String] {
        let isBass = instrumentType.localizedCaseInsensitiveContains("бас")
        let presets = isBass ? [] : builtInTunings.filter { $0.value.count == stringCount }.keys.map { $0 }
        let custom = game.savedTunings.filter { $0.value.count == stringCount }.keys.map { $0 }
        return ["Стандартный"] + Array(Set(presets).union(custom)).sorted()
    }
    private var currentMIDIs: [Int] {
        if tuningName == "Стандартный" { return standardMIDIs }
        let isBass = instrumentType.localizedCaseInsensitiveContains("бас")
        let notes = game.savedTunings[tuningName] ?? (isBass ? nil : builtInTunings[tuningName])
        guard let notes else { return standardMIDIs }
        let parsed = notes.compactMap(midiNumber(for:))
        return parsed.count == stringCount ? parsed : standardMIDIs
    }

    private func saveCustomTuning() {
        let cleanName = newTuningName.trimmingCharacters(in: .whitespacesAndNewlines)
        let notes = newTuningNotes.split(whereSeparator: \.isWhitespace).map(String.init)
        let parsed = notes.compactMap(midiNumber(for:))
        guard !cleanName.isEmpty, notes.count == stringCount, parsed.count == stringCount else {
            tuningErrorMessage = "Введи название и ровно \(stringCount) нот. Например: E2 A2 D3 G3 B3 E4."
            showTuningError = true
            return
        }
        guard builtInTunings[cleanName] == nil else {
            tuningErrorMessage = "Это название занято встроенным строем. Выбери другое."
            showTuningError = true
            return
        }
        game.savedTunings[cleanName] = notes
        tuningName = cleanName
        showAddTuning = false
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                screenHeader("Визуализатор грифа", "24 ЛАДА")
                VStack(alignment: .leading, spacing: 10) {
                    Text("Строй гитары").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    HStack(spacing: 10) {
                        Menu {
                            Section("Базовые строи") {
                                ForEach(builtInTunings.keys.filter { builtInTunings[$0]?.count == stringCount }.sorted(), id: \.self) { name in
                                    Button {
                                        tuningName = name
                                    } label: {
                                        if tuningName == name {
                                            Label(name, systemImage: "checkmark")
                                        } else {
                                            Text(name)
                                        }
                                    }
                                }
                            }
                            let customNames = game.savedTunings.keys.filter { game.savedTunings[$0]?.count == stringCount }.sorted()
                            if !customNames.isEmpty {
                                Section("Мои строи") {
                                    ForEach(customNames, id: \.self) { name in
                                        Button {
                                            tuningName = name
                                        } label: {
                                            if tuningName == name {
                                                Label(name, systemImage: "checkmark")
                                            } else {
                                                Text(name)
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(tuningName).font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.down").font(.caption.bold())
                            }
                            .foregroundStyle(Color.primary)
                            .padding(12)
                            .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .frame(maxWidth: .infinity)

                        Button {
                            newTuningName = "Мой строй"
                            newTuningNotes = standardMIDIs.map(GuitarSetup.pitchName(for:)).joined(separator: " ")
                            showAddTuning = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundStyle(AppPalette.charcoal)
                                .frame(width: 44, height: 44)
                                .background(AppPalette.ice, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Добавить пользовательский строй")
                    }
                    Text("Выбрано: \(stringCount) струн. В списке показаны только строи с таким же количеством нот.")
                        .font(.caption2).foregroundStyle(Color.primary.opacity(0.5))
                }
                .padding(14).glassCard()

                VStack(alignment: .leading, spacing: 9) {
                    Text("Гриф · свайпай по горизонтали").font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                Text("Стр.").font(.system(size: 8, weight: .bold)).frame(width: 32, height: 22)
                                ForEach(0...24, id: \.self) { fret in
                                    Text("\(fret)").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.primary.opacity(0.7)).frame(width: 42, height: 22)
                                }
                            }
                            VStack(spacing: 0) {
                                ForEach(leftHanded ? Array(currentMIDIs.indices) : Array(currentMIDIs.indices.reversed()), id: \.self) { string in
                                    HStack(spacing: 0) {
                                        Text("\(GuitarSetup.stringNumber(for: string, count: stringCount))")
                                            .font(.caption2.bold()).foregroundStyle(AppPalette.ice).frame(width: 32)
                                        ForEach(0...24, id: \.self) { fret in
                                            let midi = currentMIDIs[string] + fret
                                            let pitch = ((midi % 12) + 12) % 12
                                            ZStack {
                                                Rectangle().fill(LinearGradient(colors: [Color(red: 0.42, green: 0.26, blue: 0.15), Color(red: 0.25, green: 0.14, blue: 0.09)], startPoint: .top, endPoint: .bottom))
                                                if fret > 0 {
                                                    Rectangle().fill(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 3).frame(maxWidth: .infinity, alignment: .leading)
                                                }
                                                Rectangle().fill(.white.opacity(0.34)).frame(height: string == currentMIDIs.startIndex ? 2.2 : 1.2)
                                                Circle().fill(pitchColors[pitch]).frame(width: 27, height: 27)
                                                    .overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 0.8))
                                                Text(GuitarSetup.pitchName(for: midi)).font(.system(size: 8, weight: .bold)).foregroundStyle(.black).minimumScaleFactor(0.65)
                                            }.frame(width: 42, height: 35)
                                        }
                                    }
                                }
                            }.overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(red: 0.65, green: 0.43, blue: 0.25).opacity(0.65), lineWidth: 1))
                        }.padding(7).background(Color(red: 0.13, green: 0.08, blue: 0.055), in: RoundedRectangle(cornerRadius: 12))
                    }
                    HStack(spacing: 12) {
                        Label("Ноты на грифе", systemImage: "circle.fill").foregroundStyle(AppPalette.ice)
                        Spacer()
                        Text("\(stringCount) струн · 24 лада").font(.caption2).foregroundStyle(Color.primary.opacity(0.55))
                    }.font(.caption2)
                }.padding(13).glassCard()
            }.padding(18)
        }
        .alert("Добавить свой строй", isPresented: $showAddTuning) {
            TextField("Название строя", text: $newTuningName)
            TextField("Ноты через пробел", text: $newTuningNotes)
            Button("Отмена", role: .cancel) { }
            Button("Сохранить") { saveCustomTuning() }
        } message: {
            Text("Введи ноты от самой толстой струны к самой тонкой. Нужно ровно \(stringCount) нот, например E2 A2 D3 G3 B3 E4.")
        }
        .alert("Не удалось добавить строй", isPresented: $showTuningError) {
            Button("Понятно", role: .cancel) { }
        } message: {
            Text(tuningErrorMessage)
        }
        .onAppear {
            if !tuningOptions.contains(tuningName) { tuningName = tuningOptions.first ?? "Стандартный" }
            newTuningNotes = standardMIDIs.map(GuitarSetup.pitchName(for:)).joined(separator: " ")
        }
        .onChange(of: stringCount) { _, _ in
            tuningName = tuningOptions.first ?? "Стандартный"
            newTuningNotes = standardMIDIs.map(GuitarSetup.pitchName(for:)).joined(separator: " ")
        }
        .onChange(of: instrumentType) { _, _ in
            tuningName = tuningOptions.first ?? "Стандартный"
            newTuningNotes = standardMIDIs.map(GuitarSetup.pitchName(for:)).joined(separator: " ")
        }
        .onChange(of: tuningOptions) { _, options in
            if !options.contains(tuningName) { tuningName = options.first ?? "Standard" }
        }
    }
}


// MARK: - Recording studio

struct StudioTrack: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var name: String
    var fileName: String
    var color: Int = 0
    var offset: Double = 0
    var volume: Float = 1
    var pan: Float = 0
    var pitchSemitones: Int = 0
    var trimStart: Double = 0
    var trimEnd: Double = 0
    var duration: Double = 0
}

private final class StudioRecorderBox {
    private let lock = NSLock()
    private var file: AVAudioFile?
    func set(_ newFile: AVAudioFile?) { lock.lock(); file = newFile; lock.unlock() }
    func write(_ buffer: AVAudioPCMBuffer) {
        lock.lock()
        defer { lock.unlock() }
        try? file?.write(from: buffer)
    }
    func close() { lock.lock(); file = nil; lock.unlock() }
}

@MainActor
final class StudioAudioEngine: ObservableObject {
    static let shared = StudioAudioEngine()
    private let engine = AVAudioEngine()
    private let recorder = StudioRecorderBox()
    private var players: [UUID: AVAudioPlayerNode] = [:]
    private var pitchUnits: [UUID: AVAudioUnitTimePitch] = [:]
    private let clickPlayer = AVAudioPlayerNode()
    private var isClickAttached = false
    private var tapInstalled = false
    private var activeRecordingURL: URL?
    @Published private(set) var isRecording = false
    @Published private(set) var isPlaying = false

    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = base.appendingPathComponent("ToneGlassStudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    func fileURL(_ name: String) -> URL { directory.appendingPathComponent(name) }

    func duration(of track: StudioTrack) -> Double {
        guard let file = try? AVAudioFile(forReading: fileURL(track.fileName)), file.fileFormat.sampleRate > 0 else { return 0 }
        return Double(file.length) / file.fileFormat.sampleRate
    }

    private func configureSession(startEngine: Bool = true) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetooth])
        try session.setActive(true)
        if !isClickAttached {
            engine.attach(clickPlayer)
            engine.connect(clickPlayer, to: engine.mainMixerNode, format: nil)
            isClickAttached = true
        }
        if startEngine && !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
    }

    private func clickBuffer(sampleRate: Double, accent: Bool) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(max(1, Int(sampleRate * 0.045)))
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let samples = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let frequency = accent ? 1450.0 : 950.0
        for i in 0..<Int(frames) {
            let t = Double(i) / sampleRate
            let envelope = exp(-t * 75.0)
            samples[i] = Float(sin(2 * Double.pi * frequency * t) * envelope * (accent ? 0.52 : 0.34))
        }
        return buffer
    }

    private func scheduleMetronome(bpm: Int, beatsPerBar: Int, startHost: UInt64, count: Int) {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        let rate = format.sampleRate > 0 ? format.sampleRate : 44100
        guard let strong = clickBuffer(sampleRate: rate, accent: true),
              let soft = clickBuffer(sampleRate: rate, accent: false) else { return }
        let interval = 60.0 / Double(max(30, min(300, bpm)))
        for beat in 0..<count {
            let seconds = Double(beat) * interval
            let host = startHost + AVAudioTime.hostTime(forSeconds: seconds)
            let when = AVAudioTime(hostTime: host)
            clickPlayer.scheduleBuffer(beat % max(1, beatsPerBar) == 0 ? strong : soft, at: when, options: [])
        }
        if !clickPlayer.isPlaying { clickPlayer.play(at: AVAudioTime(hostTime: startHost)) }
    }

    private func scheduleTracks(_ tracks: [StudioTrack], startHost: UInt64) throws {
        for track in tracks {
            let url = fileURL(track.fileName)
            guard FileManager.default.fileExists(atPath: url.path),
                  let file = try? AVAudioFile(forReading: url) else { continue }
            let format = file.processingFormat
            let player = AVAudioPlayerNode()
            let pitch = AVAudioUnitTimePitch()
            pitch.pitch = Float(track.pitchSemitones * 100)
            player.volume = max(0, min(1, track.volume))
            player.pan = max(-1, min(1, track.pan))
            engine.attach(player)
            engine.attach(pitch)
            engine.connect(player, to: pitch, format: format)
            engine.connect(pitch, to: engine.mainMixerNode, format: nil)
            let sampleRate = file.fileFormat.sampleRate
            let startFrame = AVAudioFramePosition(max(0, track.trimStart) * sampleRate)
            let naturalEnd = Double(file.length) / sampleRate
            let endSeconds = track.trimEnd > 0 ? min(naturalEnd, track.trimEnd) : naturalEnd
            let frameCount = AVAudioFrameCount(max(0, min(Double(file.length) - Double(startFrame), (endSeconds - track.trimStart) * sampleRate)))
            guard frameCount > 0 else { engine.detach(player); engine.detach(pitch); continue }
            let when = AVAudioTime(hostTime: startHost + AVAudioTime.hostTime(forSeconds: max(0, track.offset)))
            player.scheduleSegment(file, startingFrame: startFrame, frameCount: frameCount, at: when, completionHandler: nil)
            players[track.id] = player
            pitchUnits[track.id] = pitch
            player.play(at: AVAudioTime(hostTime: startHost))
        }
    }

    func play(_ tracks: [StudioTrack], bpm: Int, beatsPerBar: Int, metronome: Bool) throws {
        stopPlayback()
        try configureSession()
        let start = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.18)
        try scheduleTracks(tracks, startHost: start)
        if metronome { scheduleMetronome(bpm: bpm, beatsPerBar: beatsPerBar, startHost: start, count: 2400) }
        isPlaying = true
    }

    func beginRecording(overdub: [StudioTrack], bpm: Int, beatsPerBar: Int, metronome: Bool, countInBars: Int) async throws -> String {
        guard !isRecording else { throw NSError(domain: "ToneGlassStudio", code: 1, userInfo: [NSLocalizedDescriptionKey: "Запись уже идёт."]) }
        let microphoneGranted = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
        guard microphoneGranted else {
            throw NSError(domain: "ToneGlassStudio", code: 3, userInfo: [NSLocalizedDescriptionKey: "Разреши ToneGlass доступ к микрофону в настройках iPhone."])
        }
        stopPlayback()
        // Activate the recording route first, but don't start the engine until
        // the microphone tap has been installed with the hardware input format.
        try configureSession(startEngine: false)
        let session = AVAudioSession.sharedInstance()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            let routeName = session.currentRoute.inputs.map { $0.portName }.joined(separator: ", ")
            let detail = routeName.isEmpty ? "iOS не обнаружила активный аудиовход." : "Активный вход: \(routeName)."
            throw NSError(domain: "ToneGlassStudio", code: 2, userInfo: [NSLocalizedDescriptionKey: "Микрофон обнаружен, но аудиодвижок не получил формат сигнала (частота: \(inputFormat.sampleRate), каналов: \(inputFormat.channelCount)). \(detail) Перезапусти приложение и попробуй снова."])
        }

        let interval = 60.0 / Double(max(30, min(300, bpm)))
        let countIn = max(0, countInBars) * max(1, beatsPerBar)
        let startHost = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.16 + Double(countIn) * interval)
        if metronome {
            let clickStart = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.08)
            scheduleMetronome(bpm: bpm, beatsPerBar: beatsPerBar, startHost: clickStart, count: 2400)
        }

        if countIn > 0 {
            try await Task.sleep(nanoseconds: UInt64(Double(countIn) * interval * 1_000_000_000))
        }

        let name = "studio-\(UUID().uuidString).caf"
        let url = fileURL(name)
        let file = try AVAudioFile(forWriting: url, settings: inputFormat.settings)
        recorder.set(file)
        activeRecordingURL = url
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 2048, format: inputFormat) { [recorder] buffer, _ in
            recorder.write(buffer)
        }
        tapInstalled = true
        if !engine.isRunning {
            engine.prepare()
            try engine.start()
        }
        try scheduleTracks(overdub, startHost: startHost)
        isRecording = true
        isPlaying = !overdub.isEmpty
        return name
    }

    func stopRecording() -> (String?, Double) {
        guard isRecording else { return (nil, 0) }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        recorder.close()
        isRecording = false
        let url = activeRecordingURL
        activeRecordingURL = nil
        let seconds: Double
        if let url, let file = try? AVAudioFile(forReading: url), file.fileFormat.sampleRate > 0 {
            seconds = Double(file.length) / file.fileFormat.sampleRate
        } else { seconds = 0 }
        stopPlayback()
        return (url?.lastPathComponent, seconds)
    }

    func stopPlayback() {
        players.values.forEach { $0.stop(); engine.detach($0) }
        pitchUnits.values.forEach { engine.detach($0) }
        players.removeAll()
        pitchUnits.removeAll()
        clickPlayer.stop()
        isPlaying = false
    }

    func stopAll() {
        if isRecording { _ = stopRecording() } else { stopPlayback() }
        if engine.isRunning { engine.stop() }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

struct RecordingStudioView: View {
    @StateObject private var audio = StudioAudioEngine.shared
    @State private var tracks: [StudioTrack] = []
    @State private var bpm = 100
    @State private var beatsPerBar = 4
    @State private var metronomeEnabled = true
    @State private var countInBars = 1
    @State private var isCountingIn = false
    @State private var recordingName = "Новая дорожка"
    @State private var errorText: String?
    @State private var showDelete: UUID?
    @State private var showMicAlert = false
    private let colors: [Color] = [AppPalette.sage, AppPalette.ice, .orange, .purple, .pink, .cyan]

    private var projectKey: String { "ToneGlass.Studio.Tracks.v1" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("СТУДИЯ ЗАПИСИ").font(.caption.bold()).tracking(1.3).foregroundStyle(AppPalette.ice)
                            Text("Многодорожечная запись").font(.title2.bold())
                        }
                        Spacer()
                        Image(systemName: "waveform").font(.title).foregroundStyle(AppPalette.ice)
                    }
                    TextField("Название новой дорожки", text: $recordingName)
                        .padding(12).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11))
                    HStack(spacing: 10) {
                        settingStepper("BPM", value: $bpm, range: 30...300)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("РАЗМЕР").font(.caption2.bold()).foregroundStyle(.secondary)
                            Picker("Размер", selection: $beatsPerBar) {
                                ForEach([2,3,4,5,6,7,8,9,12], id: \.self) { Text("\($0)/4").tag($0) }
                            }.pickerStyle(.menu).tint(AppPalette.ice)
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Toggle(isOn: $metronomeEnabled) {
                        Label("Метроном при записи и воспроизведении", systemImage: "metronome")
                    }.tint(AppPalette.sage)
                    HStack {
                        Text("Отсчёт перед записью").font(.subheadline)
                        Spacer()
                        Picker("Отсчёт", selection: $countInBars) {
                            Text("Без отсчёта").tag(0)
                            Text("1 такт").tag(1)
                            Text("2 такта").tag(2)
                        }.pickerStyle(.segmented).frame(maxWidth: 210)
                    }
                }.padding(15).glassCard()

                HStack(spacing: 10) {
                    Button {
                        if audio.isRecording {
                            let result = audio.stopRecording()
                            if let file = result.0 {
                                var track = StudioTrack(name: recordingName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Дорожка \(tracks.count + 1)" : recordingName, fileName: file, color: tracks.count % colors.count, duration: result.1)
                                track.offset = 0
                                tracks.append(track)
                                saveTracks()
                                recordingName = "Новая дорожка"
                            }
                        } else {
                            startRecording()
                        }
                    } label: {
                        Label(audio.isRecording ? "Завершить" : "Запись", systemImage: audio.isRecording ? "stop.fill" : "record.circle")
                            .font(.headline).frame(maxWidth: .infinity).padding(14)
                            .foregroundStyle(.white).background(audio.isRecording ? Color.red : AppPalette.sage, in: RoundedRectangle(cornerRadius: 14))
                    }.disabled(isCountingIn)
                    Button {
                        do {
                            if audio.isPlaying { audio.stopPlayback() }
                            else { try audio.play(tracks, bpm: bpm, beatsPerBar: beatsPerBar, metronome: metronomeEnabled) }
                        } catch { errorText = error.localizedDescription }
                    } label: {
                        Label(audio.isPlaying ? "Стоп" : "Слушать", systemImage: audio.isPlaying ? "stop.fill" : "play.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(14)
                            .foregroundStyle(Color.primary).background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14))
                    }.disabled(audio.isRecording || isCountingIn || tracks.isEmpty)
                }

                if isCountingIn {
                    HStack { ProgressView(); Text("Подготовка записи…").font(.subheadline) }
                        .frame(maxWidth: .infinity).padding(12).glassCard()
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("ДОРОЖКИ").font(.caption.bold()).tracking(1.2).foregroundStyle(.secondary)
                        Spacer()
                        Text("\(tracks.count)").font(.caption.monospacedDigit()).foregroundStyle(AppPalette.ice)
                    }
                    if tracks.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "waveform.path").font(.system(size: 34)).foregroundStyle(AppPalette.ice.opacity(0.7))
                            Text("Пока нет дорожек").font(.headline)
                            Text("Запиши ритм-гитару, затем добавь соло поверх неё.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        }.frame(maxWidth: .infinity).padding(24).glassCard()
                    } else {
                        ForEach($tracks) { $track in
                            trackCard(track: $track)
                        }
                    }
                }
                if let errorText {
                    Text(errorText).font(.caption).foregroundStyle(.red)
                }
                Text("Дорожки хранятся на этом iPhone. Во время наложения предыдущие партии и метроном воспроизводятся, а микрофон записывает новую партию отдельно. Для чистого клика лучше использовать наушники.")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(16)
        }
        .onAppear(perform: loadTracks)
        .onChange(of: tracks) { _, _ in saveTracks() }
        .onDisappear { if audio.isRecording { let _ = audio.stopRecording() }; audio.stopAll() }
        .alert("Не удалось начать запись", isPresented: $showMicAlert) {
            Button("ОК", role: .cancel) { }
        } message: { Text(errorText ?? "Проверь доступ к микрофону в настройках iPhone.") }
    }

    private func settingStepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption2.bold()).foregroundStyle(.secondary)
            HStack(spacing: 9) {
                Button { value.wrappedValue = max(range.lowerBound, value.wrappedValue - 1) } label: { Image(systemName: "minus.circle.fill") }
                Text("\(value.wrappedValue)").font(.headline.monospacedDigit())
                Button { value.wrappedValue = min(range.upperBound, value.wrappedValue + 1) } label: { Image(systemName: "plus.circle.fill") }
            }.tint(AppPalette.ice).padding(10).frame(maxWidth: .infinity).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func trackCard(track: Binding<StudioTrack>) -> some View {
        let item = track.wrappedValue
        let color = colors[item.color % colors.count]
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 4).fill(color).frame(width: 7, height: 38)
                TextField("Название дорожки", text: track.name).font(.subheadline.bold())
                Spacer()
                Menu {
                    Button("Удалить дорожку", role: .destructive) { deleteTrack(item) }
                    Button("Сбросить положение") { track.offset.wrappedValue = 0; track.trimStart.wrappedValue = 0; track.trimEnd.wrappedValue = 0 }
                } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            }
            HStack {
                Label(String(format: "%.1f сек", item.duration), systemImage: "waveform")
                Spacer()
                Text("Тон: \(item.pitchSemitones > 0 ? "+" : "")\(item.pitchSemitones)").monospacedDigit()
            }.font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text("Положение на шкале"); Spacer(); Text(String(format: "%.1f с", item.offset)) }
                    .font(.caption2).foregroundStyle(.secondary)
                Slider(value: track.offset, in: 0...max(30, item.offset + 30))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text("Громкость"); Spacer(); Text("\(Int(item.volume * 100))%") }.font(.caption2).foregroundStyle(.secondary)
                Slider(value: track.volume, in: 0...1)
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text("Панорама"); Spacer(); Text(item.pan < -0.05 ? "Лево" : (item.pan > 0.05 ? "Право" : "Центр")) }.font(.caption2).foregroundStyle(.secondary)
                Slider(value: track.pan, in: -1...1)
            }
            HStack {
                Text("Тональность").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Button { track.pitchSemitones.wrappedValue = max(-12, item.pitchSemitones - 1) } label: { Image(systemName: "minus.circle.fill") }
                Text("\(item.pitchSemitones > 0 ? "+" : "")\(item.pitchSemitones)").font(.caption.monospacedDigit()).frame(minWidth: 32)
                Button { track.pitchSemitones.wrappedValue = min(12, item.pitchSemitones + 1) } label: { Image(systemName: "plus.circle.fill") }
            }.tint(AppPalette.ice)
            if item.duration > 0 {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Обрезка начала: \(item.trimStart, specifier: "%.1f") с").font(.caption2).foregroundStyle(.secondary)
                    Slider(value: track.trimStart, in: 0...max(0.1, item.duration - 0.1))
                    Text("Обрезка конца: \(item.trimEnd == 0 ? item.duration : item.trimEnd, specifier: "%.1f") с").font(.caption2).foregroundStyle(.secondary)
                    Slider(value: Binding(get: { item.trimEnd == 0 ? item.duration : item.trimEnd }, set: { track.trimEnd.wrappedValue = $0 }), in: max(0.1, item.trimStart + 0.1)...max(0.2, item.duration))
                }
            }
        }.padding(13).glassCard()
    }

    private func startRecording() {
        errorText = nil
        isCountingIn = true
        Task {
            do {
                _ = try await audio.beginRecording(overdub: tracks, bpm: bpm, beatsPerBar: beatsPerBar, metronome: metronomeEnabled, countInBars: countInBars)
                isCountingIn = false
            } catch {
                errorText = error.localizedDescription
                isCountingIn = false
                showMicAlert = true
            }
        }
    }

    private func loadTracks() {
        guard let data = UserDefaults.standard.data(forKey: projectKey),
              let decoded = try? JSONDecoder().decode([StudioTrack].self, from: data) else { return }
        tracks = decoded.filter { FileManager.default.fileExists(atPath: audio.fileURL($0.fileName).path) }
        for index in tracks.indices {
            if tracks[index].duration <= 0 { tracks[index].duration = audio.duration(of: tracks[index]) }
        }
    }

    private func saveTracks() {
        guard let data = try? JSONEncoder().encode(tracks) else { return }
        UserDefaults.standard.set(data, forKey: projectKey)
    }

    private func deleteTrack(_ track: StudioTrack) {
        try? FileManager.default.removeItem(at: audio.fileURL(track.fileName))
        tracks.removeAll { $0.id == track.id }
        saveTracks()
    }
}

// MARK: - Tab editor

struct TabEditorEvent: Codable, Identifiable {
    var id = UUID()
    var measure: Int
    var step: Int
    var stringIndex: Int
    var fret: Int
    var durationSteps: Int
    var isRest: Bool = false
}

struct TabEditorView: View {
    @State private var title = "Моя композиция"
    @State private var numerator = 4
    @State private var denominator = 4
    @State private var bpm = 120
    @State private var events: [TabEditorEvent] = []
    @State private var selectedMeasure = 0
    @State private var selectedStep = 0
    @State private var selectedString = 0
    @State private var selectedFret = 0
    @State private var selectedDuration = 4
    @State private var isPlaying = false
    @State private var playhead = 0
    @State private var showExport = false
    @State private var exportImage: UIImage?
    @State private var showShare = false
    @State private var exportKind = 0
    @State private var showSaved = false
    @State private var showDeleteConfirmation = false
    @State private var lastPlaybackStep = Date.distantPast

    private let stringNames = ["e", "B", "G", "D", "A", "E"]
    private let durationOptions: [(String, Int)] = [("1/16", 1), ("1/8", 2), ("1/4", 4), ("1/2", 8), ("Целая", 16)]
    private var stepsPerMeasure: Int { max(1, numerator * 16 / denominator) }
    private var measureCount: Int { max(2, max((events.map(\.measure).max() ?? 0) + 2, selectedMeasure + 2)) }
    private var totalSteps: Int { measureCount * stepsPerMeasure }
    private var selectedEvent: TabEditorEvent? {
        events.first { $0.measure == selectedMeasure && $0.step == selectedStep && $0.stringIndex == selectedString && !$0.isRest }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    HStack(spacing: 8) {
                        TextField("Название композиции", text: $title)
                            .font(.headline)
                            .textFieldStyle(.plain)
                        Spacer(minLength: 4)
                        Button { undoLastEvent() } label: { Image(systemName: "undo") }
                            .disabled(events.isEmpty)
                        Button { saveDraft() } label: { Image(systemName: "square.and.arrow.down") }
                        Button { showExport = true } label: { Image(systemName: "square.and.arrow.up") }
                    }
                    .padding(14).glassCard()

                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("РАЗМЕР").font(.caption2.bold()).foregroundStyle(.secondary)
                            Menu {
                                ForEach([2,3,4,5,6,7,9,12], id: \.self) { top in
                                    Button("\(top)/4") { numerator = top; denominator = 4; normalizeSelection() }
                                }
                                Divider()
                                ForEach([6,9,12], id: \.self) { top in
                                    Button("\(top)/8") { numerator = top; denominator = 8; normalizeSelection() }
                                }
                            } label: {
                                HStack { Text("\(numerator)/\(denominator)").font(.headline); Image(systemName: "chevron.down").font(.caption) }
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("ТЕМП").font(.caption2.bold()).foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                Button { bpm = max(30, bpm - 1) } label: { Image(systemName: "minus.circle.fill") }
                                Text("\(bpm)").font(.headline.monospacedDigit())
                                Button { bpm = min(1000, bpm + 1) } label: { Image(systemName: "plus.circle.fill") }
                                Text("BPM").font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity).padding(12)
                                .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }.padding(14).glassCard()

                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text("РИТМ").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                            Spacer()
                            Text("Доли такта").font(.caption2).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 3) {
                            ForEach(0..<stepsPerMeasure, id: \.self) { step in
                                let isBeat = step % max(1, 16 / denominator) == 0
                                Text(isBeat ? "\(step / max(1, 16 / denominator) + 1)" : "·")
                                    .font(.system(size: 10, weight: isBeat ? .bold : .regular))
                                    .foregroundStyle(isBeat ? AppPalette.ice : .secondary)
                                    .frame(maxWidth: .infinity).frame(height: 27)
                                    .background(step == selectedStep ? AppPalette.sage.opacity(0.28) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 5))
                            }
                        }
                        Text("Одна ячейка — шестнадцатая доля. Выбери позицию в табулатуре ниже.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }.padding(14).glassCard()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("ТАБУЛАТУРА").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                            Spacer()
                            Text("← прокручивай →").font(.caption2).foregroundStyle(.secondary)
                        }
                        ScrollView(.horizontal, showsIndicators: true) {
                            HStack(alignment: .top, spacing: 12) {
                                ForEach(0..<measureCount, id: \.self) { measure in
                                    measureCard(measure)
                                }
                            }.padding(.vertical, 3)
                        }
                        Text("Такт добавляется автоматически по мере заполнения композиции.")
                            .font(.caption2).foregroundStyle(.secondary)
                    }.padding(14).glassCard()

                    VStack(alignment: .leading, spacing: 12) {
                        Text("ДОБАВИТЬ ЭЛЕМЕНТ").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
                        HStack {
                            Text("Такт \(selectedMeasure + 1), позиция \(selectedStep + 1)")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            Picker("Струна", selection: $selectedString) {
                                ForEach(0..<6, id: \.self) { index in
                                    Text("\(stringNames[index]) струна").tag(index)
                                }
                            }.pickerStyle(.menu).tint(AppPalette.ice)
                            Spacer()
                            Stepper("Лад \(selectedFret)", value: $selectedFret, in: 0...24)
                                .font(.subheadline)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("ДЛИТЕЛЬНОСТЬ").font(.caption2.bold()).foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                ForEach(0..<durationOptions.count, id: \.self) { index in
                                    let option = durationOptions[index]
                                    Button {
                                        selectedDuration = option.1
                                    } label: {
                                        Text(option.0).font(.caption.weight(.semibold))
                                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                                            .background(selectedDuration == option.1 ? AppPalette.sage.opacity(0.3) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                                            .overlay(RoundedRectangle(cornerRadius: 9).stroke(selectedDuration == option.1 ? AppPalette.sage : .clear, lineWidth: 1))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        HStack(spacing: 9) {
                            Button { addNote() } label: {
                                Label("Добавить ноту", systemImage: "plus")
                                    .frame(maxWidth: .infinity).padding(12)
                                    .background(AppPalette.sage.opacity(0.24), in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                            Button { addRest() } label: {
                                Label("Пауза", systemImage: "pause")
                                    .frame(maxWidth: .infinity).padding(12)
                                    .background(AppPalette.ice.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
                            }.buttonStyle(.plain)
                        }
                        if selectedEvent != nil {
                            Button(role: .destructive) { removeSelectedEvent() } label: {
                                Label("Удалить выбранную ноту", systemImage: "trash")
                                    .font(.caption.weight(.semibold)).frame(maxWidth: .infinity).padding(10)
                            }
                        }
                    }.padding(14).glassCard()
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 18)
            }

            HStack(spacing: 24) {
                Button { playhead = 0; selectedMeasure = 0; selectedStep = 0 } label: { Image(systemName: "backward.end.fill") }
                Button {
                    if !isPlaying { lastPlaybackStep = Date() }
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2).frame(width: 48, height: 48)
                        .background(AppPalette.ice.opacity(0.2), in: Circle())
                }
                Button { isPlaying = false; playhead = 0 } label: { Image(systemName: "stop.fill") }
                Spacer()
                Text("Такт \(playhead / max(1, stepsPerMeasure) + 1)")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22).padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .navigationBarHidden(true)
        .onAppear(perform: loadDraft)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            guard isPlaying else { return }
            let interval = 60.0 / Double(max(30, bpm)) / 4.0
            guard Date().timeIntervalSince(lastPlaybackStep) >= interval else { return }
            lastPlaybackStep = Date()
            if true {
                playhead = (playhead + 1) % max(1, totalSteps)
                if playhead % max(1, 16 / denominator) == 0 {
                    AudioServicesPlaySystemSound(1104)
                }
                selectedMeasure = playhead / stepsPerMeasure
                selectedStep = playhead % stepsPerMeasure
            }
        }
        .sheet(isPresented: $showExport) {
            exportSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showShare) {
            if let exportImage { TabEditorShareSheet(items: [exportImage]) }
        }
        .alert("Табулатура сохранена", isPresented: $showSaved) {
            Button("Хорошо", role: .cancel) { }
        } message: {
            Text("Черновик сохранён на этом iPhone.")
        }
        .alert("Удалить элемент?", isPresented: $showDeleteConfirmation) {
            Button("Отмена", role: .cancel) { }
            Button("Удалить", role: .destructive) { removeSelectedEvent() }
        }
    }

    private func measureCard(_ measure: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("ТАКТ \(measure + 1)").font(.caption.bold()).foregroundStyle(AppPalette.ice)
                Spacer()
                if measure == selectedMeasure { Image(systemName: "scope").foregroundStyle(AppPalette.sage) }
            }
            ForEach(0..<6, id: \.self) { string in
                HStack(spacing: 2) {
                    Text(stringNames[string]).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary).frame(width: 12)
                    ForEach(0..<stepsPerMeasure, id: \.self) { step in
                        let event = events.first { $0.measure == measure && $0.step == step && $0.stringIndex == string && !$0.isRest }
                        Button {
                            selectedMeasure = measure
                            selectedStep = step
                            selectedString = string
                            if let event { selectedFret = event.fret; selectedDuration = event.durationSteps }
                        } label: {
                            Text(event.map { String($0.fret) } ?? (measure == selectedMeasure && step == selectedStep && string == selectedString ? "·" : ""))
                                .font(.system(size: 9, weight: .bold, design: .rounded))
                                .foregroundStyle(event == nil ? (measure == selectedMeasure && step == selectedStep && string == selectedString ? AppPalette.ice : .secondary) : AppPalette.charcoal)
                                .frame(width: 19, height: 25)
                                .background(event == nil ? (measure == selectedMeasure && step == selectedStep && string == selectedString ? AppPalette.ice.opacity(0.22) : .white.opacity(0.035)) : AppPalette.sage, in: RoundedRectangle(cornerRadius: 5))
                        }.buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 3) {
                ForEach(0..<stepsPerMeasure, id: \.self) { step in
                    let rest = events.first { $0.measure == measure && $0.step == step && $0.isRest }
                    Button {
                        selectedMeasure = measure; selectedStep = step
                    } label: {
                        Text(rest == nil ? "·" : "П")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(rest == nil ? .secondary : AppPalette.ice)
                            .frame(width: 19, height: 17)
                            .background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 4))
                    }.buttonStyle(.plain)
                }
            }.padding(.leading, 14)
        }
        .padding(10)
        .background(.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(measure == selectedMeasure ? AppPalette.ice.opacity(0.45) : .white.opacity(0.07), lineWidth: 1))
    }

    private var exportSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Экспорт композиции").font(.title3.bold())
            exportOption("Только табулатура", symbol: "text.alignleft", kind: 0)
            exportOption("Только ноты", symbol: "music.note", kind: 1)
            exportOption("Ноты + табулатура", symbol: "rectangle.split.2x1", kind: 2)
            Button {
                createExport()
            } label: {
                Label("Создать изображение PNG", systemImage: "square.and.arrow.down")
                    .font(.headline).frame(maxWidth: .infinity).padding(13)
                    .background(AppPalette.sage.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
            }.buttonStyle(.plain).disabled(events.isEmpty)
            Text("Откроется системное меню iOS: можно сохранить изображение в Фото или Файлы.")
                .font(.caption2).foregroundStyle(.secondary)
        }.padding(22)
    }

    private func exportOption(_ label: String, symbol: String, kind: Int) -> some View {
        Button { exportKind = kind } label: {
            HStack {
                Image(systemName: symbol).frame(width: 25)
                Text(label)
                Spacer()
                if exportKind == kind { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppPalette.sage) }
            }
            .padding(12)
            .background(exportKind == kind ? AppPalette.sage.opacity(0.18) : .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }

    private func addNote() {
        events.removeAll { $0.measure == selectedMeasure && $0.step == selectedStep && $0.stringIndex == selectedString && !$0.isRest }
        events.append(TabEditorEvent(measure: selectedMeasure, step: selectedStep, stringIndex: selectedString, fret: selectedFret, durationSteps: selectedDuration))
        events.sort { ($0.measure, $0.step, $0.stringIndex) < ($1.measure, $1.step, $1.stringIndex) }
        if selectedStep + selectedDuration >= stepsPerMeasure {
            selectedMeasure += 1
            selectedStep = 0
        } else {
            selectedStep += selectedDuration
        }
        saveDraftSilently()
    }

    private func addRest() {
        events.removeAll { $0.measure == selectedMeasure && $0.step == selectedStep && $0.isRest }
        events.append(TabEditorEvent(measure: selectedMeasure, step: selectedStep, stringIndex: -1, fret: 0, durationSteps: selectedDuration, isRest: true))
        if selectedStep + selectedDuration >= stepsPerMeasure {
            selectedMeasure += 1; selectedStep = 0
        } else { selectedStep += selectedDuration }
        saveDraftSilently()
    }

    private func removeSelectedEvent() {
        events.removeAll { $0.measure == selectedMeasure && $0.step == selectedStep && ($0.stringIndex == selectedString || $0.isRest) }
        saveDraftSilently()
    }

    private func undoLastEvent() {
        guard !events.isEmpty else { return }
        events.removeLast()
        saveDraftSilently()
    }

    private func normalizeSelection() {
        selectedStep = min(selectedStep, max(0, stepsPerMeasure - 1))
        selectedMeasure = min(selectedMeasure, max(0, measureCount - 1))
    }

    private func loadDraft() {
        guard let data = UserDefaults.standard.data(forKey: "ToneGlass.TabEditor.Draft"),
              let draft = try? JSONDecoder().decode([TabEditorEvent].self, from: data) else { return }
        events = draft
    }

    private func saveDraftSilently() {
        if let data = try? JSONEncoder().encode(events) {
            UserDefaults.standard.set(data, forKey: "ToneGlass.TabEditor.Draft")
        }
    }

    private func saveDraft() {
        saveDraftSilently()
        showSaved = true
    }

    @MainActor private func createExport() {
        let document = TabEditorExportDocument(title: title, events: events, kind: exportKind, numerator: numerator, denominator: denominator, bpm: bpm)
        let renderer = ImageRenderer(content: document.frame(width: 1100))
        renderer.scale = 2
        guard let image = renderer.uiImage else { return }
        exportImage = image
        showExport = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showShare = true }
    }
}

struct TabEditorExportDocument: View {
    let title: String
    let events: [TabEditorEvent]
    let kind: Int
    let numerator: Int
    let denominator: Int
    let bpm: Int
    private let strings = ["e", "B", "G", "D", "A", "E"]
    private let openMIDIs = [64, 59, 55, 50, 45, 40]

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(title.isEmpty ? "Без названия" : title).font(.system(size: 34, weight: .bold))
            Text("\(numerator)/\(denominator)     ♩ = \(bpm)").font(.system(size: 20)).foregroundStyle(.secondary)
            if kind == 1 || kind == 2 { notationBlock }
            if kind == 0 || kind == 2 { tabBlock }
            Text("Создано в ToneGlass").font(.system(size: 12)).foregroundStyle(.secondary)
        }
        .padding(45)
        .foregroundStyle(.black)
        .background(.white)
    }

    private var notationBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("НОТНАЯ ЗАПИСЬ").font(.system(size: 16, weight: .bold))
            ForEach(0..<5, id: \.self) { line in
                Rectangle().fill(.black.opacity(0.65)).frame(height: 1)
                    .overlay(alignment: .leading) {
                        if line == 2 {
                            HStack(spacing: 12) {
                                Text("𝄞").font(.system(size: 38))
                                ForEach(events.filter { !$0.isRest }.prefix(24)) { event in
                                    let midi = openMIDIs[min(5, max(0, event.stringIndex))] + event.fret
                                    VStack(spacing: 1) {
                                        Circle().fill(.black).frame(width: 10, height: 7)
                                        Text(noteName(midi)).font(.system(size: 9))
                                    }.offset(y: CGFloat(64 - midi) * 1.2)
                                }
                            }
                        }
                    }
            }
            Text("Высоты нот рассчитаны по стандартному строю E–A–D–G–B–E.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(.vertical, 8)
    }

    private var tabBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ТАБУЛАТУРА").font(.system(size: 16, weight: .bold))
            ForEach(0..<6, id: \.self) { string in
                HStack(spacing: 8) {
                    Text(strings[string]).font(.system(size: 13, weight: .bold)).frame(width: 18)
                    Rectangle().fill(.black.opacity(0.6)).frame(height: 1)
                        .overlay(alignment: .leading) {
                            HStack(spacing: 22) {
                                ForEach(events.filter { $0.stringIndex == string && !$0.isRest }.prefix(30)) { event in
                                    Text("\(event.fret)").font(.system(size: 12, weight: .bold))
                                        .padding(.horizontal, 2).background(.white)
                                }
                            }
                        }
                }
            }
        }.padding(.vertical, 8)
    }

    private func noteName(_ midi: Int) -> String {
        let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
        return names[(midi % 12 + 12) % 12] + "\(midi / 12 - 1)"
    }
}

struct TabEditorShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}


struct CapoView: View {
    @State private var capo = 2
    @State private var selectedRoot = "C"
    @State private var selectedSuffix = ""
    @State private var progression: [String] = ["Am", "F", "C", "G"]
    @State private var activeSlot: Int? = nil
    private let roots = pitchNames
    private let suffixes = ["", "m", "7", "maj7", "m7", "m7♭5", "dim", "aug", "sus2", "sus4", "6", "9"]
    private var chosenChord: String { selectedRoot + selectedSuffix }
    private var shouldReplaceSelected: Bool { if let slot = activeSlot, progression.indices.contains(slot) { return !progression[slot].isEmpty }; return false }
    private var transposed: [String] { progression.map { $0.isEmpty ? "" : transpose($0, by: capo) } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Каподастр", "ТРАНСПОНИРОВАНИЕ")
                VStack(alignment: .leading, spacing: 10) {
                    Text("Каподастр на ладу").font(.headline)
                    HStack {
                        Button { capo = max(0, capo - 1) } label: { Image(systemName: "minus.circle.fill") }
                        Spacer(); Text(capo == 0 ? "Без каподастра" : "\(capo) лад").font(.title2.bold()).foregroundStyle(AppPalette.ice)
                        Spacer(); Button { capo = min(12, capo + 1) } label: { Image(systemName: "plus.circle.fill") }
                    }.font(.title2).buttonStyle(.plain)
                    Slider(value: Binding(get: { Double(capo) }, set: { capo = Int($0) }), in: 0...12, step: 1).tint(AppPalette.sage)
                }.padding(16).glassCard().padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Добавить аккорд").font(.headline)
                    Text("Основная нота").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 8) {
                        ForEach(roots, id: \.self) { note in
                            Button { selectedRoot = note } label: {
                                Text(note).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 11)
                                    .background(selectedRoot == note ? AppPalette.ice : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
                                    .foregroundStyle(selectedRoot == note ? AppPalette.charcoal : Color.primary)
                            }.buttonStyle(.plain)
                        }
                    }
                    Text("Тип аккорда").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 8) {
                        ForEach(suffixes, id: \.self) { suffix in
                            Button { selectedSuffix = suffix } label: {
                                Text(suffix.isEmpty ? "maj" : suffix).font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 10)
                                    .background(selectedSuffix == suffix ? AppPalette.sage.opacity(0.85) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                                    .foregroundStyle(Color.primary)
                            }.buttonStyle(.plain)
                        }
                    }
                    Button {
                        if let slot = activeSlot, progression.indices.contains(slot) { progression[slot] = chosenChord }
                        else { progression.append(chosenChord) }
                        activeSlot = nil
                    } label: { Label(shouldReplaceSelected ? "Заменить аккорд" : "Добавить аккорд", systemImage: shouldReplaceSelected ? "arrow.triangle.2.circlepath" : "plus") }
                    .buttonStyle(.borderedProminent).tint(AppPalette.sage)
                }.padding(16).glassCard().padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 12) {
                    HStack { Text("Моя последовательность").font(.headline); Spacer(); Button("Добавить слот") { if progression.count < 8 { progression.append(""); activeSlot = progression.count - 1 } }.font(.caption); Button("Очистить") { progression = []; activeSlot = nil }.font(.caption) }
                    if progression.isEmpty { Text("Добавь аккорды выше").foregroundStyle(Color.primary.opacity(0.5)).font(.caption) }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(progression.indices, id: \.self) { i in
                            Button { activeSlot = i } label: {
                                VStack(spacing: 4) { Text(progression[i].isEmpty ? "+" : progression[i]).font(.title3.bold()); Text("№\(i + 1)").font(.caption2) }
                                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                                    .background(activeSlot == i ? AppPalette.ice.opacity(0.2) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(activeSlot == i ? AppPalette.ice : .white.opacity(0.08), lineWidth: 1))
                            }.buttonStyle(.plain).contextMenu { Button("Удалить", role: .destructive) { progression.remove(at: i); activeSlot = nil } }
                        }
                    }
                    Divider().overlay(.white.opacity(0.12))
                    Text("Результат с каподастром").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    Text(transposed.filter { !$0.isEmpty }.joined(separator: "   ")).font(.title2.bold()).foregroundStyle(AppPalette.ice).lineLimit(2)
                    if let slot = activeSlot, progression.indices.contains(slot) { Text("Выбран слот №\(slot + 1): \(progression[slot].isEmpty ? "пустой" : progression[slot])").font(.caption).foregroundStyle(AppPalette.ice) }
                    Text("Каподастр повышает каждый аккорд на выбранное число полутонов.").font(.caption).foregroundStyle(Color.primary.opacity(0.5))
                }.padding(16).glassCard().padding(.horizontal, 18)
            }.padding(.bottom, 20)
        }
    }

    private func transpose(_ chord: String, by: Int) -> String {
        guard by > 0, let first = chord.first else { return chord }
        var root = String(first); var length = 1
        if let next = chord.dropFirst().first, ["♯", "♭", "#", "b"].contains(String(next)) { root.append(next); length = 2 }
        let normalized = root.replacingOccurrences(of: "♭", with: "b").replacingOccurrences(of: "♯", with: "#")
        let flats = ["Db":"C♯", "Eb":"D♯", "Gb":"F♯", "Ab":"G♯", "Bb":"A♯"]
        let canonical = flats[normalized] ?? normalized.replacingOccurrences(of: "#", with: "♯")
        guard let index = roots.firstIndex(of: canonical) else { return chord }
        return roots[(index + by) % 12] + String(chord.dropFirst(length))
    }
}

struct IntervalsView: View {
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6

    @State private var selectedInterval = 4
    @State private var rootString = 0
    @State private var rootFret = 0
    @State private var directionUp = true
    @State private var showIntervalPicker = false

    private let intervals: [(name: String, semitones: Int, description: String)] = [
        ("Чистая прима", 0, "0 полутонов · та же нота"),
        ("Малая секунда", 1, "1 полутон"),
        ("Большая секунда", 2, "2 полутона"),
        ("Малая терция", 3, "3 полутона"),
        ("Большая терция", 4, "4 полутона"),
        ("Чистая кварта", 5, "5 полутонов"),
        ("Тритон", 6, "6 полутонов"),
        ("Чистая квинта", 7, "7 полутонов"),
        ("Малая секста", 8, "8 полутонов"),
        ("Большая секста", 9, "9 полутонов"),
        ("Малая септима", 10, "10 полутонов"),
        ("Большая септима", 11, "11 полутонов"),
        ("Чистая октава", 12, "12 полутонов"),
        ("Малая нона", 13, "13 полутонов"),
        ("Большая нона", 14, "14 полутонов"),
        ("Малая децима", 15, "15 полутонов"),
        ("Большая децима", 16, "16 полутонов"),
        ("Чистая ундецима", 17, "17 полутонов"),
        ("Чистая дуодецима", 19, "19 полутонов"),
        ("Двойная октава", 24, "24 полутона")
    ]

    private var openMIDIs: [Int] {
        GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount)
    }
    private var safeRootString: Int {
        min(max(0, rootString), max(0, openMIDIs.count - 1))
    }
    private var rootMIDI: Int {
        guard openMIDIs.indices.contains(safeRootString) else { return 40 + rootFret }
        return openMIDIs[safeRootString] + rootFret
    }
    private var interval: (name: String, semitones: Int, description: String) {
        intervals.indices.contains(selectedInterval) ? intervals[selectedInterval] : intervals[4]
    }
    private var targetMIDI: Int {
        max(0, rootMIDI + (directionUp ? interval.semitones : -interval.semitones))
    }
    private var rootName: String { GuitarSetup.noteName(for: rootMIDI) }
    private var targetName: String { GuitarSetup.noteName(for: targetMIDI) }
    private var stringNames: [String] { openMIDIs.map(GuitarSetup.pitchName(for:)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Библиотека интервалов", "ИНТЕРАКТИВНЫЙ ГРИФ")

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Выбранный интервал").font(.caption).foregroundStyle(Color.primary.opacity(0.58))
                            Text(interval.name).font(.title3.bold()).foregroundStyle(AppPalette.ice)
                        }
                        Spacer()
                        Button {
                            showIntervalPicker = true
                        } label: {
                            Label("Выбрать", systemImage: "slider.horizontal.3")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppPalette.charcoal)
                                .padding(.horizontal, 14).padding(.vertical, 11)
                                .background(AppPalette.ice, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Text(interval.description)
                        .font(.caption)
                        .foregroundStyle(Color.primary.opacity(0.58))
                    Picker("Направление", selection: $directionUp) {
                        Text("Вверх").tag(true)
                        Text("Вниз").tag(false)
                    }
                    .pickerStyle(.segmented)
                }
                .padding(16).glassCard().padding(.horizontal, 18)

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Гриф гитары").font(.headline)
                        Spacer()
                        Text("Нажми на любую ноту").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    }
                    fretboard
                    HStack(spacing: 8) {
                        legendDot(color: AppPalette.sage, title: "Основа")
                        legendDot(color: AppPalette.ice, title: "Интервал")
                    }
                    HStack(spacing: 10) {
                        noteCard(title: "Исходная нота", note: rootName, color: AppPalette.sage)
                        Image(systemName: "arrow.right").font(.headline).foregroundStyle(AppPalette.ice)
                        noteCard(title: interval.name, note: targetName, color: AppPalette.ice)
                    }
                    Text("Выбери другую ноту на грифе — расположение интервала автоматически перестроится от неё.")
                        .font(.caption).foregroundStyle(Color.primary.opacity(0.58))
                }
                .padding(16).glassCard().padding(.horizontal, 18)
            }
            .padding(.bottom, 22)
        }
        .sheet(isPresented: $showIntervalPicker) {
            intervalPickerSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onAppear {
            rootString = min(max(0, stringCount - 1), max(0, openMIDIs.count - 1))
        }
        .onChange(of: stringCount) { _, value in
            rootString = min(max(0, value - 1), max(0, openMIDIs.count - 1))
            rootFret = min(rootFret, 24)
        }
        .onChange(of: instrumentType) { _, _ in
            rootString = min(max(0, stringCount - 1), max(0, openMIDIs.count - 1))
        }
    }

    private var intervalPickerSheet: some View {
        NavigationStack {
            List {
                ForEach(Array(intervals.enumerated()), id: \.offset) { index, item in
                    Button {
                        selectedInterval = index
                        showIntervalPicker = false
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name).font(.body.weight(.semibold)).foregroundStyle(Color.primary)
                                Text(item.description).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selectedInterval == index {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(AppPalette.sage)
                            }
                        }
                        .padding(.vertical, 3)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(selectedInterval == index ? AppPalette.sage.opacity(0.12) : Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
            .navigationTitle("Выбор интервала")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { showIntervalPicker = false }
                }
            }
        }
    }

    private var fretboard: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(" ").frame(width: 34)
                    ForEach(0...24, id: \.self) { fret in
                        Text(fret == 0 ? "Откр." : "\(fret)")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.65))
                            .frame(width: 36, height: 22)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(openMIDIs.indices.reversed(), id: \.self) { string in
                        HStack(spacing: 0) {
                            Text("\(GuitarSetup.stringNumber(for: string, count: stringCount)) · \(stringNames[string])")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(AppPalette.ice)
                                .frame(width: 34)
                            ForEach(0...24, id: \.self) { fret in
                                let midi = openMIDIs[string] + fret
                                let isRoot = string == safeRootString && fret == rootFret
                                let isInterval = !isRoot && midi % 12 == targetMIDI % 12
                                Button {
                                    rootString = string
                                    rootFret = fret
                                } label: {
                                    ZStack {
                                        Rectangle().fill(
                                            LinearGradient(
                                                colors: [
                                                    Color(red: 0.39, green: 0.23, blue: 0.13),
                                                    Color(red: 0.25, green: 0.13, blue: 0.08)
                                                ],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                        if fret > 0 {
                                            Rectangle()
                                                .fill(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                                                .frame(width: 3)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                        Rectangle()
                                            .fill(.white.opacity(0.32))
                                            .frame(height: string == openMIDIs.count - 1 ? 1.5 : string == 0 ? 2.5 : 1.8)
                                        if isRoot || isInterval {
                                            Circle()
                                                .fill(isRoot ? AppPalette.sage : AppPalette.ice)
                                                .frame(width: 23, height: 23)
                                                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                                                .overlay(
                                                    Text(GuitarSetup.noteName(for: midi))
                                                        .font(.system(size: 8, weight: .heavy, design: .rounded))
                                                        .minimumScaleFactor(0.55)
                                                        .lineLimit(1)
                                                        .foregroundStyle(AppPalette.charcoal)
                                                )
                                                .shadow(color: (isRoot ? AppPalette.sage : AppPalette.ice).opacity(0.35), radius: 5)
                                        }
                                    }
                                    .frame(width: 36, height: 31)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(red: 0.65, green: 0.43, blue: 0.25).opacity(0.65), lineWidth: 1))
            }
            .padding(7)
            .background(Color(red: 0.12, green: 0.075, blue: 0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private func legendDot(color: Color, title: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title).font(.caption2).foregroundStyle(Color.primary.opacity(0.7))
        }
    }

    private func noteCard(title: String, note: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(note).font(.title3.bold()).foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(Color.primary.opacity(0.62)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity).padding(10)
        .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

struct ScalesView: View {
    @State private var root = "C"
    @State private var scale = "Мажор"
    @State private var position = 1
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6

    private var openMIDIs: [Int] {
        GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount)
    }
    private let roots = pitchNames
    private let patterns: [String: [Int]] = [
        "Мажор": [0, 2, 4, 5, 7, 9, 11],
        "Минор": [0, 2, 3, 5, 7, 8, 10],
        "Минорная пентатоника": [0, 3, 5, 7, 10],
        "Мажорная пентатоника": [0, 2, 4, 7, 9],
        "Блюзовая гамма": [0, 3, 5, 6, 7, 10]
    ]

    private var rootIndex: Int { roots.firstIndex(of: root) ?? 0 }
    private var scaleIntervals: [Int] { patterns[scale] ?? patterns["Мажор"]! }
    private var degreesByPitch: [Int: Int] {
        Dictionary(uniqueKeysWithValues: scaleIntervals.enumerated().map {
            ((rootIndex + $0.element) % 12, $0.offset + 1)
        })
    }
    private var positionRange: ClosedRange<Int> {
        let lower = (position - 1) * 4
        return lower...(lower + 4)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Тренажёр гамм", "ВЫБЕРИ ГАММУ И ПОЗИЦИЮ")

                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Гамма").font(.caption).foregroundStyle(.secondary)
                            Picker("Гамма", selection: $scale) {
                                ForEach(patterns.keys.sorted(), id: \.self) { name in Text(name).tag(name) }
                            }
                            .pickerStyle(.menu)
                            .tint(AppPalette.ice)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Тональность").font(.caption).foregroundStyle(.secondary)
                            Picker("Тональность", selection: $root) {
                                ForEach(roots, id: \.self) { note in Text(note).tag(note) }
                            }
                            .pickerStyle(.menu)
                            .tint(AppPalette.ice)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.1))
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 11) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Вариант игры").font(.headline)
                                Text("Выбери одну аппликатуру").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(position) из 5")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AppPalette.ice)
                        }
                        HStack(spacing: 8) {
                            ForEach(1...5, id: \.self) { option in
                                Button { withAnimation(.easeInOut(duration: 0.18)) { position = option } } label: {
                                    VStack(spacing: 3) {
                                        Text("\(option)").font(.subheadline.bold())
                                        Text(option == 1 ? "1–4" : "\((option - 1) * 4)–\(option * 4)")
                                            .font(.system(size: 8, weight: .medium))
                                    }
                                    .foregroundStyle(position == option ? AppPalette.charcoal : Color.primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(position == option ? AppPalette.ice : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    fretboard

                    HStack(spacing: 12) {
                        ForEach(1...min(7, scaleIntervals.count), id: \.self) { degree in
                            HStack(spacing: 4) {
                                Circle().fill(scaleColor(degree)).frame(width: 9, height: 9)
                                Text("\(degree)").font(.caption2.weight(.bold))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .glassCard()
            }
            .padding(18)
        }
    }

    private var fretboard: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(" ").frame(width: 34)
                    ForEach(0...24, id: \.self) { fret in
                        Text(fret == 0 ? "Откр." : "\(fret)")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.primary.opacity(0.65))
                            .frame(width: 36, height: 22)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(openMIDIs.indices.reversed(), id: \.self) { string in
                        HStack(spacing: 0) {
                            Text("\(GuitarSetup.stringNumber(for: string, count: stringCount)) · \(GuitarSetup.pitchName(for: openMIDIs[string]))")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(AppPalette.ice)
                                .frame(width: 34)
                            ForEach(0...24, id: \.self) { fret in
                                let midi = openMIDIs[string] + fret
                                let degree = degreesByPitch[midi % 12]
                                let highlighted = positionRange.contains(fret) && degree != nil
                                ZStack {
                                    Rectangle().fill(LinearGradient(colors: [Color(red: 0.39, green: 0.23, blue: 0.13), Color(red: 0.25, green: 0.13, blue: 0.08)], startPoint: .top, endPoint: .bottom))
                                    if fret > 0 {
                                        Rectangle().fill(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: 3).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    Rectangle().fill(.white.opacity(0.32))
                                        .frame(height: string == openMIDIs.count - 1 ? 1.5 : string == 0 ? 2.5 : 1.8)
                                    if highlighted, let degree {
                                        Circle().fill(scaleColor(degree))
                                            .frame(width: 24, height: 24)
                                            .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                                            .overlay(Text("\(degree)").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white))
                                            .shadow(color: scaleColor(degree).opacity(0.35), radius: 4)
                                    }
                                }
                                .frame(width: 36, height: 31)
                            }
                        }
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(red: 0.65, green: 0.43, blue: 0.25).opacity(0.65), lineWidth: 1))
            }
            .padding(7)
            .background(Color(red: 0.12, green: 0.075, blue: 0.05), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func scaleColor(_ degree: Int) -> Color {
        [Color(red: 0.78, green: 0.25, blue: 0.31), .orange, .yellow, .green, .blue, .purple, .pink][(degree - 1) % 7]
    }
}

struct ProgressionView: View {
    @StateObject private var game = GameStore.shared
    @State private var key = "C major"
    @State private var pendingKey = "C major"
    @State private var showKeyPicker = false
    @State private var mode = 0
    @State private var selectedRoot = "C"
    @State private var selectedType = ""
    @State private var sequence: [String] = ["", "", "", ""]
    @State private var selectedSlot: Int? = nil
    @State private var generated = "C · Am · F · G"
    private let roots = pitchNames
    private let types = ["", "m", "7", "maj7", "m7", "m7♭5", "dim", "aug", "sus2", "sus4", "6", "9"]
    private var chosenChord: String { selectedRoot + selectedType }
    private var slotsFull: [String] { sequence.filter { !$0.isEmpty } }
    private var keyParts: (root: String, minor: Bool) {
        let parts = key.split(separator: " ", omittingEmptySubsequences: true)
        return (parts.first.map(String.init) ?? "C", parts.dropFirst().first == "minor")
    }
    private var keyTitle: String { key.replacingOccurrences(of: " major", with: " мажор").replacingOccurrences(of: " minor", with: " минор") }

    private func chordsForKey(_ selectedKey: String) -> [String] {
        let parts = selectedKey.split(separator: " ", omittingEmptySubsequences: true)
        let root = parts.first.map(String.init) ?? "C"
        let isMinor = parts.dropFirst().first == "minor"
        let rootIndex = pitchNames.firstIndex(of: root) ?? 0
        let intervals = isMinor ? [0, 2, 3, 5, 7, 8, 10] : [0, 2, 4, 5, 7, 9, 11]
        let qualities = isMinor ? ["m", "dim", "", "m", "m", "", ""] : ["", "m", "m", "", "", "m", "dim"]
        return intervals.indices.map { index in
            pitchNames[(rootIndex + intervals[index]) % 12] + qualities[index]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Генератор последовательностей", "АККОРДОВЫЕ ЦЕПОЧКИ")
                Picker("Режим", selection: $mode) { Text("Создать").tag(0); Text("Продолжить мою").tag(1) }.pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 16) {
                    if mode == 0 {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 10) {
                                Button { pendingKey = key; showKeyPicker = true } label: {
                                    Label("Тональность", systemImage: "music.note")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.vertical, 11).padding(.horizontal, 13)
                                        .background(AppPalette.ice.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
                                }.buttonStyle(.plain)
                                Spacer(minLength: 4)
                                Text(keyTitle).font(.headline).foregroundStyle(AppPalette.ice).lineLimit(1)
                            }
                            Button("Сгенерировать последовательность") {
                                let pool = chordsForKey(key)
                                let patterns = [[0,4,5,3],[0,5,3,4],[5,3,0,4],[0,3,4,0],[1,4,0,5]]
                                let pattern = patterns.randomElement() ?? [0,4,5,3]
                                generated = pattern.map { pool[$0] }.joined(separator: " · ")
                                sequence = pattern.map { pool[$0] } + Array(repeating: "", count: 4)
                                selectedSlot = nil
                            }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Выбери аккорд карточками").font(.headline)
                            Text("Основная нота").font(.caption).foregroundStyle(.secondary)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 7) {
                                ForEach(roots, id: \.self) { note in
                                    Button(note) { selectedRoot = note }.font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10).background(selectedRoot == note ? AppPalette.ice : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(selectedRoot == note ? AppPalette.charcoal : Color.primary)
                                }
                            }
                            Text("Тип аккорда").font(.caption).foregroundStyle(.secondary)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 7) {
                                ForEach(types, id: \.self) { type in
                                    Button(type.isEmpty ? "Major" : type) { selectedType = type }.font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 10).background(selectedType == type ? AppPalette.sage : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9)).foregroundStyle(Color.primary)
                                }
                            }
                            Text("Последовательность").font(.headline).padding(.top, 5)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 8) {
                                ForEach(sequence.indices, id: \.self) { index in
                                    Button { selectedSlot = index } label: {
                                        VStack(spacing: 5) { Text(sequence[index].isEmpty ? "+" : sequence[index]).font(.title3.bold()); Text("Слот \(index + 1)").font(.system(size: 9)) }
                                            .frame(maxWidth: .infinity).frame(height: 65).background(selectedSlot == index ? AppPalette.ice.opacity(0.24) : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(selectedSlot == index ? AppPalette.ice : .white.opacity(0.08), lineWidth: selectedSlot == index ? 2 : 1))
                                    }.buttonStyle(.plain)
                                }
                            }
                            HStack {
                                Button(selectedSlot != nil && !sequence[selectedSlot!].isEmpty ? "Заменить аккорд" : "Добавить аккорд") {
                                    if let slot = selectedSlot { sequence[slot] = chosenChord }
                                    else if let empty = sequence.firstIndex(where: { $0.isEmpty }) { sequence[empty] = chosenChord }
                                    else { sequence.append(chosenChord) }
                                    generated = sequence.filter { !$0.isEmpty }.joined(separator: " · ")
                                    selectedSlot = nil
                                }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                                Button("Очистить") { sequence = Array(repeating: "", count: max(4, sequence.count)); selectedSlot = nil }.buttonStyle(.bordered)
                            }
                            Text("Нажми на слот, чтобы выделить его. Выбери ноту и тип, затем замени только этот аккорд.").font(.caption).foregroundStyle(.secondary)
                        }
                    }

                    Divider().overlay(.white.opacity(0.12))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Текущая последовательность").font(.headline)
                        Text(mode == 1 ? slotsFull.joined(separator: " · ") : generated).font(.title3.bold()).foregroundStyle(AppPalette.ice)
                    }
                    Button("Сохранить последовательность") {
                        let value = mode == 1 ? slotsFull.joined(separator: " · ") : generated
                        if !value.isEmpty && !game.savedProgressions.contains(value) { game.savedProgressions.insert(value, at: 0) }
                    }.buttonStyle(.bordered)
                    Text("Сохранённые последовательности").font(.headline)
                    ForEach(game.savedProgressions, id: \.self) { item in
                        HStack {
                            Text(item).frame(maxWidth: .infinity, alignment: .leading)
                            Button { generated = item; sequence = item.components(separatedBy: " · "); mode = 1 } label: { Image(systemName: "arrow.uturn.backward") }
                            Button(role: .destructive) { game.savedProgressions.removeAll { $0 == item } } label: { Image(systemName: "trash") }
                        }.padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(15)
                .glassCard()
            }.padding(.horizontal, 18).padding(.bottom, 22)
        }
        .sheet(isPresented: $showKeyPicker) {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Text("Мажорные тональности").font(.headline)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(pitchNames, id: \.self) { root in
                                keyChoice("\(root) major", title: "\(root) мажор")
                            }
                        }
                        Text("Минорные тональности").font(.headline).padding(.top, 4)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                            ForEach(pitchNames, id: \.self) { root in
                                keyChoice("\(root) minor", title: "\(root) минор")
                            }
                        }
                    }.padding(18)
                }
                .background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
                .navigationTitle("Выбор тональности")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Отмена") { showKeyPicker = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Выбрать") { key = pendingKey; showKeyPicker = false }
                            .disabled(!pitchNames.contains(String(pendingKey.split(separator: " ").first ?? "")))
                    }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private func keyChoice(_ value: String, title: String) -> some View {
        Button { pendingKey = value } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .foregroundStyle(pendingKey == value ? AppPalette.charcoal : Color.primary)
                .background(pendingKey == value ? AppPalette.ice : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(pendingKey == value ? AppPalette.ice : .white.opacity(0.08), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// MARK: - Settings and profile

struct SettingsView: View {
    @ObservedObject var tuner: TunerEngine
    @StateObject private var game = GameStore.shared
    @AppStorage("ToneGlass.AppearanceTheme") private var appearanceTheme = "Тёмная"
    @AppStorage("ToneGlass.InterfaceSize") private var interfaceSize = "Обычный"
    @AppStorage("ToneGlass.Animations") private var animationsEnabled = true
    @AppStorage("ToneGlass.AutoSensitivity") private var autoSensitivity = true
    @AppStorage("ToneGlass.InputSensitivity") private var inputSensitivity = 0.5
    @AppStorage("ToneGlass.NoiseReduction") private var noiseReduction = true
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @AppStorage("ToneGlass.LeftHanded") private var leftHanded = false
    @State private var showReset = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    screenHeader("Настройки", "TONE GLASS")
                    NavigationLink { ProfileView(tuner: tuner) } label: {
                        settingsCard("Профиль", "\(game.level) уровень · \(game.xp) XP · \(game.stars) ⭐", "person.crop.circle.fill")
                    }
                    NavigationLink { SoundMicSettingsView(tuner: tuner) } label: {
                        settingsCard("Звук и микрофон", "Чувствительность и обработка сигнала", "mic.fill")
                    }
                    NavigationLink { GuitarSettingsView(tuner: tuner) } label: {
                        settingsCard("Настройка инструмента", "Гитара, бас, скрипка и калибровка", "guitars.fill")
                    }
                    NavigationLink { AudioOutputSettingsView() } label: {
                        settingsCard("Вывод звука", "Динамик, наушники и Bluetooth", "speaker.wave.2.fill")
                    }
                    NavigationLink { NotificationsSettingsView() } label: {
                        settingsCard("Уведомления", "Напоминания и достижения на iPhone", "bell.badge.fill")
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Информация", systemImage: "info.circle").font(.headline)
                        Text("Tone Glass · версия 1.0\nГитарный тюнер и музыкальная академия.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).glassCard()
                }.padding(18)
            }
            .background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .alert("Сбросить настройки?", isPresented: $showReset) {
                Button("Отмена", role: .cancel) { }
                Button("Сбросить", role: .destructive) {
                    tuner.referenceFrequency = 440
                    tuner.inputSensitivity = 0.5
                    inputSensitivity = 0.5
                    autoSensitivity = true
                    noiseReduction = true
                    tuner.noiseReduction = true
                    tuner.automaticSensitivity = true
                    instrumentType = "Электрогитара"
                    stringCount = 6
                    leftHanded = false
                    appearanceTheme = "Тёмная"
                    interfaceSize = "Обычный"
                    animationsEnabled = true
                }
            } message: { Text("Прогресс Академии, достижения и сохранённые данные останутся без изменений.") }
        }
    }

    private func settingsCard(_ title: String, _ subtitle: String, _ icon: String) -> some View {
        HStack(spacing: 13) {
            Image(systemName: icon).font(.title2).foregroundStyle(AppPalette.ice).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).foregroundStyle(Color.primary).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(Color.primary.opacity(0.55))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Color.primary.opacity(0.4))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }
}

struct SoundMicSettingsView: View {
    @ObservedObject var tuner: TunerEngine
    @AppStorage("ToneGlass.AutoSensitivity") private var autoSensitivity = true
    @AppStorage("ToneGlass.InputSensitivity") private var inputSensitivity = 0.5
    @AppStorage("ToneGlass.NoiseReduction") private var noiseReduction = true
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Чувствительность").font(.headline)
                    Toggle("Автоматическая чувствительность", isOn: $autoSensitivity)
                        .onChange(of: autoSensitivity) { _, value in
                            tuner.automaticSensitivity = value
                            if value { tuner.inputSensitivity = 0.5 }
                        }
                    if !autoSensitivity {
                        Slider(value: $inputSensitivity, in: 0...1)
                            .onChange(of: inputSensitivity) { _, value in tuner.inputSensitivity = value }
                        Text("Чувствительность: \(Int(inputSensitivity * 100))%").font(.caption).foregroundStyle(.secondary)
                    }
                    Toggle("Шумоподавление", isOn: $noiseReduction)
                        .onChange(of: noiseReduction) { _, value in tuner.noiseReduction = value }
                }.padding(16).glassCard()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Проверка микрофона").font(.headline)
                    Text(tuner.isRunning ? "Микрофон включён. Сыграй или произнеси что-нибудь, чтобы проверить входной сигнал." : "Нажми кнопку, чтобы временно включить микрофон и проверить уровень сигнала.")
                        .font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("Входной сигнал")
                        Spacer()
                        Text("\(Int(tuner.inputLevel * 100))%").monospacedDigit().foregroundStyle(AppPalette.ice)
                    }
                    ProgressView(value: tuner.inputLevel).tint(AppPalette.sage)
                    Text(tuner.detectedNote.isEmpty ? "Нота пока не распознана" : "Распознана нота: \(tuner.detectedNote)")
                        .font(.caption.bold()).foregroundStyle(tuner.detectedNote.isEmpty ? .secondary : AppPalette.sage)
                    if let error = tuner.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                    Button {
                        if tuner.isRunning { tuner.stop() }
                        else { tuner.chromaticMode = true; tuner.start() }
                    } label: {
                        Label(tuner.isRunning ? "Остановить проверку" : "Включить микрофон", systemImage: tuner.isRunning ? "stop.fill" : "mic.fill")
                            .frame(maxWidth: .infinity).padding(12)
                    }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                }.padding(16).glassCard()
            }.padding(18)
        }
        .background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
        .navigationTitle("Звук и микрофон").navigationBarTitleDisplayMode(.inline)
        .onAppear {
            tuner.inputSensitivity = inputSensitivity
            tuner.noiseReduction = noiseReduction
            tuner.automaticSensitivity = autoSensitivity
        }
        .onDisappear { tuner.stop() }
    }
}

struct GuitarSettingsView: View {
    @ObservedObject var tuner: TunerEngine
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @AppStorage("ToneGlass.LeftHanded") private var leftHanded = false
    private var allowedStrings: [Int] { instrumentType == "Скрипка" ? [4] : (instrumentType == "Бас-гитара" ? [4, 5, 6] : [6, 7, 8, 9]) }
    var body: some View {
        Form {
            Section("Инструмент") {
                Picker("Тип инструмента", selection: $instrumentType) {
                    Text("Электрогитара").tag("Электрогитара")
                    Text("Бас-гитара").tag("Бас-гитара")
                    Text("Скрипка").tag("Скрипка")
                }
                .onChange(of: instrumentType) { _, value in
                    stringCount = value == "Скрипка" ? 4 : (value == "Бас-гитара" ? 4 : 6)
                    applyTuning()
                }
                Picker("Количество струн", selection: $stringCount) {
                    ForEach(allowedStrings, id: \.self) { count in Text("\(count)").tag(count) }
                }
                .onChange(of: stringCount) { _, _ in applyTuning() }
                Toggle("Левосторонняя ориентация", isOn: $leftHanded)
            }
            Section("Калибровка") {
                HStack { Text("Эталонная частота A4"); Spacer(); Text("\(Int(tuner.referenceFrequency)) Hz").monospacedDigit() }
                Slider(value: $tuner.referenceFrequency, in: 432...448, step: 1)
            }
            Section {
                Text("Выбранный инструмент: \(instrumentType), \(stringCount) струн.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden).background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
        .navigationTitle("Настройка инструмента").navigationBarTitleDisplayMode(.inline)
        .onAppear { if !allowedStrings.contains(stringCount) { stringCount = allowedStrings[0] }; applyTuning() }
    }
    private func applyTuning() {
        tuner.targetMIDINotes = GuitarSetup.openMIDINotes(instrumentType: instrumentType, stringCount: stringCount)
    }
}

struct AudioOutputSettingsView: View {
    var body: some View {
        Form {
            Section("Системный аудиовыход") {
                AudioRoutePicker()
                    .frame(height: 44)
                Text("Выбор устройства выполняется средствами iOS. Доступные Bluetooth-устройства появятся здесь, когда они подключены и доступны системе.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden).background(Color(red: 0.16, green: 0.20, blue: 0.19).ignoresSafeArea())
        .navigationTitle("Вывод звука").navigationBarTitleDisplayMode(.inline)
    }
}

struct AudioRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = false
        return picker
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) { }
}

struct ProfileStarShape: Shape {
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let outerRadius = min(rect.width, rect.height) * 0.5
        let innerRadius = outerRadius * 0.43
        var path = Path()
        for point in 0..<10 {
            let angle = -Double.pi / 2 + Double(point) * Double.pi / 5
            let radius = point.isMultiple(of: 2) ? outerRadius : innerRadius
            let position = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if point == 0 { path.move(to: position) } else { path.addLine(to: position) }
        }
        path.closeSubpath()
        return path
    }
}

struct ProfileView: View {
    @ObservedObject var tuner: TunerEngine
    @StateObject private var game = GameStore.shared
    @AppStorage("ToneGlass.ProfileNickname") private var nickname = "Игрок"
    @AppStorage("ToneGlass.ProfileAvatarColor") private var avatarColor = 0
    @AppStorage("ToneGlass.ProfileCustomAvatarHex") private var customAvatarHex = "#729B79"
    @State private var selectedSection = 0
    @State private var customAvatarColor = Color(red: 0.45, green: 0.61, blue: 0.47)
    @State private var showAcademyReset = false
    @State private var showSettingsReset = false
    private let avatarColors: [Color] = [
        Color(red: 0.03, green: 0.47, blue: 0.88),
        Color(red: 0.16, green: 0.76, blue: 0.34),
        Color(red: 1.00, green: 0.61, blue: 0.04),
        Color(red: 1.00, green: 0.22, blue: 0.20),
        Color(red: 0.68, green: 0.28, blue: 0.86),
        Color(red: 0.34, green: 0.32, blue: 0.84)
    ]
    private var xpInLevel: Int { game.xp % 250 }
    private var xpProgress: Double { Double(xpInLevel) / 250.0 }
    private var activeAvatarColor: Color {
        avatarColor == avatarColors.count ? customAvatarColor : avatarColors[min(max(avatarColor, 0), avatarColors.count - 1)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Picker("Раздел профиля", selection: $selectedSection) {
                    Text("Профиль").tag(0)
                    Text("Достижения").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(6)
                .background(.white.opacity(0.07), in: Capsule())

                if selectedSection == 0 {
                    profileContent
                } else {
                    achievementsContent
                }
            }
            .padding(18)
        }
        .background(Color.clear)
        .onAppear {
            if let data = UserDefaults.standard.data(forKey: "ToneGlass.ProfileCustomAvatarColorData"),
               let uiColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: UIColor.self, from: data) {
                customAvatarColor = Color(uiColor: uiColor)
            }
        }
        .navigationTitle("Профиль")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Сбросить прогресс Академии?", isPresented: $showAcademyReset) {
            Button("Отмена", role: .cancel) { }
            Button("Сбросить", role: .destructive) { game.resetAcademy() }
        } message: {
            Text("Будут удалены пройденные уроки, XP, звёзды, достижения и история обучения. Пользовательские строи, табулатуры, аккорды и последовательности останутся.")
        }
        .alert("Сбросить настройки?", isPresented: $showSettingsReset) {
            Button("Отмена", role: .cancel) { }
            Button("Сбросить", role: .destructive) {
                UserDefaults.standard.removeObject(forKey: "ToneGlass.AppearanceTheme")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.InterfaceSize")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.Animations")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.AutoSensitivity")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.InputSensitivity")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.NoiseReduction")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.InstrumentType")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.StringCount")
                UserDefaults.standard.removeObject(forKey: "ToneGlass.LeftHanded")
                tuner.referenceFrequency = 440
                tuner.inputSensitivity = 0.5
                tuner.noiseReduction = true
                tuner.automaticSensitivity = true
            }
        } message: {
            Text("Параметры приложения вернутся к исходным. Прогресс Академии и сохранённые материалы останутся.")
        }
    }

    private var profileContent: some View {
        VStack(spacing: 18) {
            VStack(spacing: 12) {
                Text(String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased().isEmpty ? "И" : String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).uppercased())
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.primary)
                    .frame(width: 104, height: 104)
                    .background(activeAvatarColor, in: Circle())
                Text("Уровень \(game.level) · \(game.xp) XP")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.ice)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 10) {
                Text("НИКНЕЙМ").font(.caption.bold()).tracking(1.2).foregroundStyle(Color.primary.opacity(0.55))
                TextField("Введите ник", text: $nickname)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .padding(14)
                    .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
                    .onChange(of: nickname) { _, value in
                        if nickname.count > 20 { nickname = String(value.prefix(20)) }
                    }
                HStack {
                    Text("Опыт")
                    Spacer()
                    Text("\(xpInLevel) / 250 XP").monospacedDigit().foregroundStyle(Color.primary.opacity(0.7))
                }.font(.subheadline.weight(.semibold))
                ProgressView(value: xpProgress).tint(AppPalette.sage).scaleEffect(x: 1, y: 1.6, anchor: .center)
                HStack {
                    HStack(spacing: 6) {
                        ProfileStarShape().fill(Color.yellow).frame(width: 18, height: 18)
                        Text("\(game.stars) звёзд")
                    }.foregroundStyle(.yellow)
                    Spacer()
                    Text("До следующего уровня: \(250 - xpInLevel) XP").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                }
            }
            .padding(16).glassCard()

            VStack(alignment: .leading, spacing: 12) {
                Text("ЦВЕТ АВАТАРА").font(.caption.bold()).tracking(1.2).foregroundStyle(Color.primary.opacity(0.55))
                HStack(spacing: 0) {
                    ForEach(avatarColors.indices, id: \.self) { index in
                        Button { avatarColor = index } label: {
                            Circle().fill(avatarColors[index]).frame(width: 42, height: 42)
                                .overlay(Circle().stroke(.white, lineWidth: avatarColor == index ? 3 : 0))
                                .frame(maxWidth: .infinity)
                        }.buttonStyle(.plain)
                    }
                    ColorPicker("Свой цвет", selection: $customAvatarColor, supportsOpacity: false)
                        .labelsHidden()
                        .frame(width: 42, height: 42)
                        .padding(5)
                        .background(Color.gray.opacity(0.22), in: Circle())
                        .overlay(Circle().stroke(avatarColor == avatarColors.count ? AppPalette.ice : .clear, lineWidth: 2))
                        .onChange(of: customAvatarColor) { _, color in
                            avatarColor = avatarColors.count
                            if let data = try? NSKeyedArchiver.archivedData(withRootObject: UIColor(color), requiringSecureCoding: false) {
                                UserDefaults.standard.set(data, forKey: "ToneGlass.ProfileCustomAvatarColorData")
                            }
                        }
                }
            }
            .padding(16).glassCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("ПРОГРЕСС АКАДЕМИИ").font(.caption.bold()).tracking(1.2).foregroundStyle(Color.primary.opacity(0.55))
                HStack {
                    Text("Пройдено уроков")
                    Spacer()
                    Text("\(game.completedLevels.count) / 50").monospacedDigit().foregroundStyle(AppPalette.ice)
                }
                ProgressView(value: Double(game.completedLevels.count), total: 50).tint(AppPalette.sage)
            }
            .padding(16).glassCard()

            Button(role: .destructive) { showAcademyReset = true } label: {
                Label("Сбросить прогресс Академии", systemImage: "arrow.counterclockwise")
                    .font(.headline).frame(maxWidth: .infinity).padding(16)
                    .foregroundStyle(.red)
                    .background(.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
            }
            Button(role: .destructive) { showSettingsReset = true } label: {
                Label("Сбросить настройки", systemImage: "gearshape.2")
                    .font(.headline).frame(maxWidth: .infinity).padding(16)
                    .foregroundStyle(.red)
                    .background(.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(.top, 2)
        }
    }

    private var achievementsContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Достижения").font(.title2.bold())
                Spacer()
                Text("\(game.achievements.count) / \(achievementNames.count)")
                    .font(.caption.monospacedDigit()).foregroundStyle(AppPalette.ice)
            }
            ForEach(achievementNames.indices, id: \.self) { index in
                let unlocked = game.achievements.contains(index)
                HStack(spacing: 12) {
                    Image(systemName: unlocked ? "medal.fill" : "lock.fill")
                        .font(.title2).foregroundStyle(unlocked ? Color.yellow : Color.primary.opacity(0.28))
                        .frame(width: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(achievementNames[index]).font(.subheadline.bold())
                        Text(achievementDetails[index]).font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    }
                    Spacer()
                    if unlocked { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppPalette.sage) }
                }
                .padding(12)
                .background(.white.opacity(unlocked ? 0.07 : 0.035), in: RoundedRectangle(cornerRadius: 13))
            }
        }
        .padding(16).glassCard()
    }
}

// MARK: - Shared UI helpers

func screenHeader(_ title:String,_ eyebrow:String)->some View {
    HStack { VStack(alignment:.leading,spacing:4) { Text(eyebrow).font(.caption2.bold()).tracking(2).foregroundStyle(AppPalette.ice); Text(title).font(.system(size:32,weight:.semibold,design:.rounded)).foregroundStyle(Color.primary) }; Spacer() }.padding(.horizontal,20).padding(.top,18)
}

extension View {
    func glassCard()->some View { self.background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:20,style:.continuous)).overlay(RoundedRectangle(cornerRadius:20,style:.continuous).stroke(.white.opacity(0.12),lineWidth:1)).shadow(color:.black.opacity(0.12),radius:16,y:7) }
}

// MARK: - Microphone tuner engine

final class TunerEngine: ObservableObject {
    @Published var detectedNote=""
    @Published var frequency:Double=0
    @Published var cents:Double=0
    @Published var isRunning=false
    @Published var errorMessage:String?
    @Published var referenceFrequency:Double=440
    @Published var inputSensitivity:Double=0.5
    @Published var noiseReduction:Bool=true
    @Published var automaticSensitivity:Bool=true
    @Published var inputLevel:Double=0
    @Published var targetMIDINotes:[Int]=[40,45,50,55,59,64]
    @Published var chromaticMode:Bool=false
    @Published var targetNote=""
    private var noiseFloor:Double=0.00015
    private let audioEngine=AVAudioEngine()
    private var lastUpdate=Date.distantPast
    var isInTune:Bool { frequency>0 && abs(cents)<5 }
    var statusText:String { guard frequency>0 else{return "Ожидает звук"}; if chromaticMode { return "Хроматический режим" }; if abs(cents)<5{return "Идеально настроено"}; return cents<0 ? "Немного ниже нужной ноты":"Немного выше нужной ноты" }

    func start() {
        errorMessage=nil
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async { guard let self else{return}; guard granted else{self.errorMessage="Разрешите доступ к микрофону в настройках iPhone.";return}; self.configureAndStart() }
        }
    }
    private func configureAndStart() {
        do {
            let session=AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord,mode:.measurement,options:[.defaultToSpeaker,.allowBluetooth])
            try session.setActive(true)
            let input=audioEngine.inputNode
            let format=input.outputFormat(forBus:0)
            guard format.sampleRate>0,format.channelCount>0 else{errorMessage="Не удалось получить сигнал микрофона.";return}
            input.removeTap(onBus:0)
            input.installTap(onBus:0,bufferSize:4096,format:format) { [weak self] buffer,_ in
                guard let self,let channel=buffer.floatChannelData?[0] else{return}
                let count=Int(buffer.frameLength); guard count>0 else{return}
                let samples=Array(UnsafeBufferPointer(start:channel,count:count))
                let rms=sqrt(samples.reduce(0.0){$0+Double($1*$1)}/Double(max(1,count)))
                if self.automaticSensitivity && rms < 0.006 { self.noiseFloor = self.noiseFloor*0.98 + rms*0.02 }
                DispatchQueue.main.async { self.inputLevel=min(1.0,rms*18.0) }
                if let pitch=Self.detectPitch(samples:samples,sampleRate:format.sampleRate, sensitivity:self.inputSensitivity, noiseReduction:self.noiseReduction, automatic:self.automaticSensitivity, noiseFloor:self.noiseFloor) { self.publish(pitch:pitch) }
            }
            audioEngine.prepare(); try audioEngine.start(); isRunning=true
        } catch { errorMessage="Не удалось запустить микрофон: \(error.localizedDescription)"; stop() }
    }
    func stop() { if audioEngine.isRunning { audioEngine.stop(); audioEngine.inputNode.removeTap(onBus:0) }; isRunning=false; frequency=0; detectedNote=""; targetNote=""; cents=0; inputLevel=0 }
    private func publish(pitch:Double) {
        let now=Date(); guard now.timeIntervalSince(lastUpdate)>0.07 else{return}; lastUpdate=now
        let midi=69+12*log2(pitch/referenceFrequency)
        let nearestChromatic=Int(midi.rounded())
        let targetMIDI = chromaticMode ? nearestChromatic : (targetMIDINotes.min(by:{ abs(Double($0)-midi) < abs(Double($1)-midi) }) ?? nearestChromatic)
        let names=["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"]
        let note=names[(nearestChromatic%12+12)%12]; let octave=(nearestChromatic/12)-1
        let targetName=names[(targetMIDI%12+12)%12]+"\((targetMIDI/12)-1)"
        let target=referenceFrequency*pow(2,Double(targetMIDI-69)/12); let offset=1200*log2(pitch/target)
        DispatchQueue.main.async { self.frequency=pitch; self.detectedNote="\(note)\(octave)"; self.targetNote=targetName; self.cents=offset }
    }
    private static func detectPitch(samples:[Float],sampleRate:Double,sensitivity:Double,noiseReduction:Bool,automatic:Bool,noiseFloor:Double)->Double? {
        guard samples.count>=2048 else{return nil}
        let rms=sqrt(samples.reduce(0.0){$0+Double($1*$1)}/Double(samples.count))
        let manualThreshold = noiseReduction ? (0.0015 + (1.0-sensitivity)*0.008) : (0.0008 + (1.0-sensitivity)*0.004)
        let threshold = automatic ? max(0.00025,noiseFloor*1.8) : max(0.00025, manualThreshold * 0.55)
        guard rms>threshold else{return nil}
        let minLag=max(2,Int(sampleRate/1500)); let maxLag=min(samples.count/2,Int(sampleRate/35)); guard maxLag>minLag else{return nil}
        var bestLag=0; var bestCorrelation = -Double.infinity
        for lag in minLag...maxLag { var corr=0.0; let limit=samples.count-lag; for i in stride(from:0,to:limit,by:2) { corr += Double(samples[i])*Double(samples[i+lag]) }; if corr>bestCorrelation { bestCorrelation=corr; bestLag=lag } }
        guard bestLag>0 else{return nil}; let result=sampleRate/Double(bestLag); return (35...1500).contains(result) ? result:nil
    }
}