import SwiftUI
import AVFoundation
import AVKit
import UIKit
import AudioToolbox
import Combine

// MARK: - Tone Glass palette

enum AppPalette {
    static let charcoal = Color(red: 46/255, green: 53/255, blue: 50/255)
    static let sage = Color(red: 114/255, green: 155/255, blue: 121/255)
    static let ice = Color(red: 174/255, green: 215/255, blue: 242/255)
    static let slate = Color(red: 104/255, green: 121/255, blue: 150/255)
    static let background = Color(red: 22/255, green: 27/255, blue: 27/255)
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

let worlds = ["Знакомство с гитарой", "Первые аккорды", "Бой и ритм", "Баррэ и техника", "Музыкальность и свобода"]
let worldSymbols = ["tent.fill", "building.2.fill", "music.note", "mountain.2.fill", "guitars.fill"]
let secretPrices = [30, 50, 70, 90, 120]
let achievementNames = [
    "Первые шаги", "Первый мир", "Двадцать уроков", "Аккордовый новичок", "Аккордовый мастер",
    "Постоянная практика", "Город ритма", "Горы гамм", "Исследователь", "Покоритель мира",
    "Звёздный ученик", "Коллекционер", "Пять уроков", "Опытный гитарист", "Легенда Tone Glass"
]
let achievementDetails = [
    "Пройди первый урок", "Полностью пройди Лагерь новичка", "Пройди 20 уроков", "Пройди 5 уровней Деревни аккордов", "Полностью пройди Деревню аккордов",
    "Пройди 15 уроков", "Полностью пройди Город ритма", "Полностью пройди Горы гамм", "Начни обучение в трёх разных мирах", "Полностью пройди любой мир",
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
                Group {
                    switch selectedTab {
                    case 0: TunerView(tuner:tuner)
                    case 1: MetronomeView()
                    case 2: ChordsView()
                    case 3: ToolsView()
                    default: SettingsView(tuner:tuner)
                    }
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                MainTabBar(selectedTab:$selectedTab)
            }
        }
        .onChange(of: selectedTab) { _, _ in
            // Любой переход между основными вкладками завершает активное прослушивание.
            tuner.stop()
        }
        .preferredColorScheme(appearanceTheme == "Светлая" ? .light : .dark)
        .tint(AppPalette.ice)
        .onAppear { tuner.referenceFrequency = 440 }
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
                Button { withAnimation(.spring(response:0.3,dampingFraction:0.82)) { selectedTab=i } } label: {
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
    @State private var tuningTab = 0
    @State private var selectedString = 5
    @State private var showAddTuning = false
    @State private var showTuningPicker = false
    @State private var newTuningName = "Мой строй"
    @State private var newTuningNotes = "E2 A2 D3 G3 B3 E4"
    private let builtIn: [String:[String]] = [
        "Standard":["E₂","A₂","D₃","G₃","B₃","E₄"],
        "Drop D":["D₂","A₂","D₃","G₃","B₃","E₄"],
        "Drop C":["C₂","G₂","C₃","F₃","A₃","D₄"],
        "D Standard":["D₂","G₂","C₃","F₃","A₃","D₄"],
        "Open G":["D₂","G₂","D₃","G₃","B₃","D₄"],
        "Open D":["D₂","A₂","D₃","F♯₃","A₃","D₄"],
        "Half-step Down":["E♭₂","A♭₂","D♭₃","G♭₃","B♭₃","E♭₄"]
    ]
    private var currentNotes: [String] { game.savedTunings[tuningName] ?? builtIn[tuningName] ?? builtIn["Standard"]! }
    private var targetNote: String { tuner.targetNote.isEmpty ? "—" : tuner.targetNote }
    private func updateTunerTarget() {
        tuner.chromaticMode=chromatic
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
                                        Text("\(6-index)").font(.system(size: 9))
                                    }.frame(maxWidth: .infinity).padding(.vertical, 8).background(selectedString == index ? AppPalette.ice : .white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(selectedString == index ? AppPalette.charcoal : Color.primary)
                                }.buttonStyle(.plain)
                            }
                        }.padding(.horizontal, 8).padding(.top, 4)
                    }
                }.padding(22).glassCard().padding(.horizontal,18)
                if false && !chromatic && showTuningPicker {
                    VStack(alignment:.leading,spacing:12) {
                    HStack { Text("Строй гитары").font(.headline); Spacer(); Button { showAddTuning=true } label: { Label("Добавить свой",systemImage:"plus").font(.caption.bold()) } }
                    Picker("",selection:$tuningTab) { Text("Готовые").tag(0); Text("Сохранённые").tag(1) }.pickerStyle(.segmented)
                    let names = tuningTab == 0 ? builtIn.keys.sorted() : game.savedTunings.keys.sorted()
                    if names.isEmpty { Text("Пока нет сохранённых строев.").font(.caption).foregroundStyle(Color.primary.opacity(0.5)) }
                    else {
                        LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:8) {
                            ForEach(names,id:\.self) { name in
                                Button { tuningName=name; showTuningPicker = false } label: {
                                    Text(name).font(.caption.bold()).foregroundStyle(tuningName==name ? AppPalette.charcoal:Color.primary).frame(maxWidth:.infinity).padding(10).background(tuningName==name ? AppPalette.ice:.white.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
                                }.buttonStyle(.plain).contextMenu { if tuningTab==1 { Button("Удалить строй",role:.destructive) { game.savedTunings.removeValue(forKey:name); if tuningName==name { tuningName="Standard" } } } }
                            }
                        }
                    }
                    Text("Обычный режим настраивает выбранную струну.").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    }.padding(16).glassCard().padding(.horizontal,18)
                }
                Button { tuner.isRunning ? tuner.stop() : tuner.start() } label: { Label(tuner.isRunning ? "Остановить" : "Начать настройку",systemImage:tuner.isRunning ? "pause.fill":"mic.fill").font(.headline).foregroundStyle(AppPalette.charcoal).frame(maxWidth:.infinity).padding(16).background(LinearGradient(colors:[AppPalette.ice,AppPalette.sage],startPoint:.leading,endPoint:.trailing),in:RoundedRectangle(cornerRadius:17)) }.padding(.horizontal,18)
                if let error=tuner.errorMessage { Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal,20) }
            }.padding(.bottom,15)
        }
        .sheet(isPresented: $showTuningPicker) {
            NavigationStack {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Категория", selection: $tuningTab) { Text("Готовые").tag(0); Text("Мои строи").tag(1) }.pickerStyle(.segmented)
                    let names = tuningTab == 0 ? builtIn.keys.sorted() : game.savedTunings.keys.sorted()
                    if names.isEmpty { ContentUnavailableView("Нет сохранённых строев", systemImage: "guitars", description: Text("Добавь свой строй кнопкой ниже.")) }
                    else { LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(names, id: \.self) { name in
                            Button { tuningName = name; showTuningPicker = false; updateTunerTarget() } label: {
                                VStack(spacing: 5) { Text(name).font(.headline); Text((game.savedTunings[name] ?? builtIn[name] ?? []).joined(separator: " · ")).font(.caption2).lineLimit(1) }
                                    .frame(maxWidth: .infinity).padding(13).background(tuningName == name ? AppPalette.ice.opacity(0.28) : Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                            }.buttonStyle(.plain).contextMenu { if tuningTab == 1 { Button("Удалить строй", role: .destructive) { game.savedTunings.removeValue(forKey: name); if tuningName == name { tuningName = "Standard"; updateTunerTarget() } } } }
                        }
                    } }
                    Button { showAddTuning = true } label: { Label("Добавить свой строй", systemImage: "plus.circle.fill").frame(maxWidth: .infinity).padding(13) }.buttonStyle(.borderedProminent)
                    Spacer(minLength: 0)
                }.padding(18).navigationTitle("Выбор строя").navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Готово") { showTuningPicker = false } } }
            }.presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        }
        .onAppear { updateTunerTarget() }
        .onDisappear { tuner.stop() }
        .onChange(of:tuningName) { _,_ in updateTunerTarget() }
        .onChange(of:chromatic) { _,_ in updateTunerTarget() }
        .alert("Добавить свой строй",isPresented:$showAddTuning) {
            TextField("Название",text:$newTuningName)
            TextField("Ноты через пробел",text:$newTuningNotes)
            Button("Отмена",role:.cancel) { }
            Button("Сохранить") {
                let notes=newTuningNotes.split(whereSeparator:\.isWhitespace).map(String.init)
                if !newTuningName.trimmingCharacters(in:.whitespaces).isEmpty && notes.count==6 {
                    game.savedTunings[newTuningName]=notes
                    tuningName=newTuningName; tuningTab=1
                }
            }
        } message: { Text("Введи шесть нот от шестой струны к первой, например E2 A2 D3 G3 B3 E4.") }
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

let guitarOpenMIDINotes = [40, 45, 50, 55, 59, 64] // E A D G B E, low to high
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
    private var generatedPitchClasses: Set<Int> {
        Set(selectedFrets.compactMap { key in
            let parts = key.split(separator: "-")
            guard parts.count == 2, let string = Int(parts[0]), let fret = Int(parts[1]), string < 6 else { return nil }
            return (guitarOpenMIDINotes[string] + fret) % 12
        })
    }
    private var generatedMIDINotes: [Int] {
        selectedFrets.compactMap { key in
            let parts = key.split(separator: "-")
            guard parts.count == 2, let string = Int(parts[0]), let fret = Int(parts[1]), string < 6 else { return nil }
            return guitarOpenMIDINotes[string] + fret
        }.sorted()
    }
    var body: some View {
        ScrollView {
            VStack(spacing:18) {
                screenHeader("Аккорды", "ГИТАРА")
                Picker("Режим", selection:$mode) { ForEach(0..<3,id:\.self) { Text(modes[$0]).tag($0) } }.pickerStyle(.segmented).padding(.horizontal,18)
                if mode == 0 {
                    VStack(alignment:.leading,spacing:14) {
                        Text("Гриф · 6 струн · 24 лада").font(.headline)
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
    private let stringNames = ["E", "A", "D", "G", "B", "e"]
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(" ").frame(width: 28)
                    ForEach(0...fretCount, id: \.self) { fret in Text("\(fret)").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.primary.opacity(0.65)).frame(width: 36, height: 22) }
                }
                VStack(spacing: 0) {
                    ForEach((0..<6).reversed(), id: \.self) { string in
                        HStack(spacing: 0) {
                            Text(stringNames[string]).font(.caption2.bold()).foregroundStyle(AppPalette.ice).frame(width: 28)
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
    private var positiveFrets: [Int] { frets.filter { $0 > 0 } }
    private var baseFret: Int { max(1, positiveFrets.min() ?? 1) }
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                ForEach(0..<6, id: \.self) { i in
                    Text(frets[i] == -1 ? "×" : frets[i] == 0 ? "○" : "●").font(.title3).foregroundStyle(frets[i] > 0 ? AppPalette.ice : .white.opacity(0.7))
                }
            }
            if baseFret > 1 { Text("Позиция от \(baseFret)-го лада").font(.caption2).foregroundStyle(AppPalette.ice) }
            ForEach(0..<5, id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(0..<6, id: \.self) { col in
                        ZStack {
                            Rectangle().fill(.white.opacity(row == 0 ? 0.48 : 0.22)).frame(height: row == 0 ? 2 : 1)
                            if frets[col] > 0 && frets[col] == baseFret + row {
                                Circle().fill(AppPalette.ice).frame(width: 17, height: 17)
                                    .overlay(Text("\(min(4, Array(Set(positiveFrets)).sorted().firstIndex(of: frets[col]) ?? 0) + 1)").font(.system(size: 9, weight: .bold)).foregroundStyle(AppPalette.charcoal))
                            }
                        }.frame(width: 24, height: 22)
                    }
                }
            }
        }.padding(12).background(.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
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
        ("Академия","graduationcap.fill","Путь обучения из пяти миров"),
        ("Визуализатор грифа","guitars.fill","Ноты на всех 24 ладах"),
        ("Редактор табулатур","music.note.list","Создавай и сохраняй табы"),
        ("Каподастр","slider.horizontal.3","Транспонирование аккордов"),
        ("Библиотека интервалов","waveform.path","Интервалы на грифе"),
        ("Тренажёр гамм","pianokeys","Изучение гамм на грифе"),
        ("Генератор последовательностей","shuffle","Создание и сохранение аккордовых цепочек")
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
                            Button { if item.0 != "Редактор табулатур" { withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) { selectedTool=item.0 } } } label: {
                                HStack(spacing:14) {
                                    Image(systemName:item.1).font(.system(size:23)).foregroundStyle(AppPalette.ice).frame(width:48,height:48).background(AppPalette.ice.opacity(0.12),in:RoundedRectangle(cornerRadius:14))
                                    VStack(alignment:.leading,spacing:4) { Text(item.0).font(.headline).foregroundStyle(Color.primary); Text(item.2).font(.caption).foregroundStyle(Color.primary.opacity(0.55)) }
                                    Spacer(); Image(systemName:"chevron.right").foregroundStyle(Color.primary.opacity(0.4))
                                }.padding(15).glassCard().opacity(item.0 == "Редактор табулатур" ? 0.42 : 1)
                                    .overlay(alignment: .topTrailing) { if item.0 == "Редактор табулатур" { Label("Временно недоступен", systemImage: "lock.fill").font(.system(size: 9, weight: .bold)).padding(6).background(.black.opacity(0.35), in: Capsule()).padding(8) } }
                            }.buttonStyle(.plain).disabled(item.0 == "Редактор табулатур")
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
            case "Академия": AcademyView()
            case "Визуализатор грифа": FretVisualizerView()
            case "Редактор табулатур": EmptyView()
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
    private var accent: Color { [AppPalette.sage, AppPalette.ice, .orange, .purple, .pink][world % 5] }
    private var symbol: String { worldSymbols[world] }
    var body: some View {
        ZStack {
            Ellipse().fill(accent.opacity(0.18)).frame(width: 154, height: 46).blur(radius: 12).offset(y: 25)
            Ellipse().fill(LinearGradient(colors: [Color(red: 0.35, green: 0.56, blue: 0.43), Color(red: 0.12, green: 0.26, blue: 0.23)], startPoint: .top, endPoint: .bottom)).frame(width: 150, height: 50).offset(y: 19)
            Path { path in
                path.move(to: CGPoint(x: 24, y: 58)); path.addLine(to: CGPoint(x: 42, y: 34)); path.addLine(to: CGPoint(x: 55, y: 50)); path.addLine(to: CGPoint(x: 76, y: 20)); path.addLine(to: CGPoint(x: 102, y: 55)); path.addLine(to: CGPoint(x: 140, y: 58)); path.closeSubpath()
            }.fill(LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.35)], startPoint: .top, endPoint: .bottom)).frame(width: 160, height: 76).offset(y: -2)
            Image(systemName: symbol).font(.system(size: 35, weight: .light)).foregroundStyle(Color.primary).shadow(color: accent.opacity(0.65), radius: 9).offset(y: -9)
            ForEach(0..<4, id: \.self) { i in
                Circle().fill(.white.opacity(0.8)).frame(width: i % 2 == 0 ? 3 : 2, height: i % 2 == 0 ? 3 : 2).offset(x: CGFloat([-66, 62, -42, 48][i]), y: CGFloat([-26, -34, 3, 10][i]))
            }
        }
    }
}

// MARK: - Academy lesson content (World 1)
// Content is intentionally kept separate from the views so new worlds can be added later.
private enum AcademyTaskKind: String {
    case info, listen, play, beat, question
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
}

private struct AcademyLesson: Identifiable {
    let id: Int
    let title: String
    let tasks: [AcademyTask]
    var isBoss: Bool = false
}

private enum AcademyContent {
    static let worldOne: [AcademyLesson] = [
        .init(id: 1, title: "Из чего состоит гитара", tasks: [
            .init(id:"1-1",kind:.info,title:"Гитара",text:"Гитары бывают разными, но основные части у них устроены похоже.",icon:"guitars.fill",imagePlaceholder:"Изображение 1.1 · Гитара с подписями"),
            .init(id:"1-2",kind:.info,title:"Три основные части",text:"Корпус создаёт объём звука, гриф нужен для нот, головка держит колки.",icon:"guitar"),
            .init(id:"1-3",kind:.info,title:"Колки и струны",text:"Колки меняют натяжение струн. Струны звучат, когда ты их дёргаешь.",icon:"tuningfork"),
            .init(id:"1-4",kind:.question,title:"Проверь себя",text:"За что мы крутим, чтобы настроить струну?",icon:"checkmark.circle.fill",choices:["За колок", "За корпус", "За лад"],correctChoice:0)
        ]),
        .init(id: 2, title: "Как сидеть и держать гитару", tasks: [
            .init(id:"2-1",kind:.info,title:"Посадка",text:"Сядь ровно. Для правши положи корпус гитары на правую ногу.",icon:"figure.seated.side",imagePlaceholder:"Изображение 1.2 · Как сидеть с гитарой"),
            .init(id:"2-2",kind:.info,title:"Положение рук",text:"Левая рука находится у грифа, правая — возле звукового отверстия.",icon:"hand.raised.fill"),
            .init(id:"2-3",kind:.info,title:"Расслабься",text:"Не поднимай плечи и не зажимай корпус. Держи гитару устойчиво.",icon:"figure.mind.and.body")
        ]),
        .init(id: 3, title: "Медиатор и первый звук", tasks: [
            .init(id:"3-1",kind:.info,title:"Как держать медиатор",text:"Держи медиатор легко между большим и указательным пальцами.",icon:"hand.point.up.fill",imagePlaceholder:"Изображение 1.3 · Как держать медиатор"),
            .init(id:"3-2",kind:.play,title:"Первый звук",text:"Дёрни любую одну струну и дай ей свободно прозвучать.",icon:"mic.fill",hint:"Выбери одну струну и щипни её отдельно."),
            .init(id:"3-3",kind:.play,title:"Дай звуку прозвучать",text:"Сыграй одну струну и послушай её звучание около двух секунд.",icon:"waveform",hint:"Не глуши струну сразу после щипка.")
        ]),
        .init(id: 4, title: "Названия струн", tasks: [
            .init(id:"4-1",kind:.info,title:"Нумерация",text:"Струн шесть. Считаем снизу вверх: самая тонкая струна — первая.",icon:"list.number"),
            .init(id:"4-2",kind:.info,title:"Названия",text:"От шестой к первой: E, A, D, G, B, E. Запомни этот порядок.",icon:"textformat.abc"),
            .init(id:"4-3",kind:.listen,title:"Послушай две E",text:"Сравни звучание толстой шестой и тонкой первой струны.",icon:"ear.fill",referenceMIDIs:[40,64]),
            .init(id:"4-4",kind:.question,title:"Проверь себя",text:"Какая струна самая толстая?",icon:"checkmark.circle.fill",choices:["Первая", "Третья", "Шестая"],correctChoice:2)
        ]),
        .init(id: 5, title: "Тюнер: одна струна", tasks: [
            .init(id:"5-1",kind:.info,title:"Зачем настраивать",text:"Настройка помогает струнам звучать на правильной высоте.",icon:"tuningfork"),
            .init(id:"5-2",kind:.info,title:"Как читать тюнер",text:"Стрелка слева означает низко, справа — высоко. Центр — строй.",icon:"gauge"),
            .init(id:"5-3",kind:.play,title:"Настрой шестую струну",text:"Сыграй открытую шестую струну. Цель — E2, стрелка должна быть по центру.",icon:"mic.fill",expectedNotes:["E2"],hint:"Проверь, что играешь именно шестую открытую струну E2."),
            .init(id:"5-4",kind:.question,title:"Проверь себя",text:"Стрелка тюнера слева от центра. Что это значит?",icon:"checkmark.circle.fill",choices:["Струна звучит ниже цели", "Струна звучит выше цели", "Струна уже настроена"],correctChoice:0)
        ]),
        .init(id: 6, title: "Настраиваем все струны", tasks: [
            .init(id:"6-1",kind:.info,title:"Порядок настройки",text:"Иди от толстой струны к тонкой: E, A, D, G, B, E.",icon:"arrow.down.to.line"),
            .init(id:"6-2",kind:.play,title:"Пятая струна",text:"Сыграй открытую пятую струну A2.",icon:"mic.fill",expectedNotes:["A2"],hint:"Пятая струна — A2."),
            .init(id:"6-3",kind:.play,title:"Четвёртая струна",text:"Сыграй открытую четвёртую струну D3.",icon:"mic.fill",expectedNotes:["D3"],hint:"Четвёртая струна — D3."),
            .init(id:"6-4",kind:.play,title:"Третья струна",text:"Сыграй открытую третью струну G3.",icon:"mic.fill",expectedNotes:["G3"],hint:"Третья струна — G3."),
            .init(id:"6-5",kind:.play,title:"Вторая струна",text:"Сыграй открытую вторую струну B3.",icon:"mic.fill",expectedNotes:["B3"],hint:"Вторая струна — B3."),
            .init(id:"6-6",kind:.play,title:"Первая струна",text:"Сыграй открытую первую струну E4.",icon:"mic.fill",expectedNotes:["E4"],hint:"Первая струна — E4.")
        ]),
        .init(id: 7, title: "Открытые струны 1 и 2", tasks: [
            .init(id:"7-1",kind:.info,title:"Открытая струна",text:"Открытая струна звучит, когда ты не прижимаешь её пальцами.",icon:"hand.tap.fill"),
            .init(id:"7-2",kind:.listen,title:"Первая струна E",text:"Послушай звучание открытой первой струны.",icon:"ear.fill",referenceMIDIs:[64]),
            .init(id:"7-3",kind:.play,title:"Сыграй E4",text:"Сыграй открытую первую струну.",icon:"mic.fill",expectedNotes:["E4"],hint:"Не прижимай струну к ладу."),
            .init(id:"7-4",kind:.listen,title:"Вторая струна B",text:"Послушай звучание открытой второй струны.",icon:"ear.fill",referenceMIDIs:[59]),
            .init(id:"7-5",kind:.play,title:"Сыграй B3",text:"Сыграй открытую вторую струну.",icon:"mic.fill",expectedNotes:["B3"],hint:"Вторая струна — B3."),
            .init(id:"7-6",kind:.play,title:"Чередуй струны",text:"Сыграй сначала первую, затем вторую струну.",icon:"mic.fill",expectedNotes:["E4","B3"],hint:"Последовательность: E4, затем B3.")
        ]),
        .init(id: 8, title: "Открытые струны 3 и 4", tasks: [
            .init(id:"8-1",kind:.listen,title:"Третья струна G",text:"Послушай открытую третью струну.",icon:"ear.fill",referenceMIDIs:[55]),
            .init(id:"8-2",kind:.play,title:"Сыграй G3",text:"Сыграй открытую третью струну.",icon:"mic.fill",expectedNotes:["G3"],hint:"Третья струна — G3."),
            .init(id:"8-3",kind:.listen,title:"Четвёртая струна D",text:"Послушай открытую четвёртую струну.",icon:"ear.fill",referenceMIDIs:[50]),
            .init(id:"8-4",kind:.play,title:"Сыграй D3",text:"Сыграй открытую четвёртую струну.",icon:"mic.fill",expectedNotes:["D3"],hint:"Четвёртая струна — D3."),
            .init(id:"8-5",kind:.play,title:"Пройди по струнам",text:"Сыграй струны по порядку: четвёртая, третья, вторая, первая.",icon:"mic.fill",expectedNotes:["D3","G3","B3","E4"],hint:"Порядок: D3, G3, B3, E4.")
        ]),
        .init(id: 9, title: "Открытые струны 5 и 6", tasks: [
            .init(id:"9-1",kind:.listen,title:"Пятая струна A",text:"Послушай открытую пятую струну.",icon:"ear.fill",referenceMIDIs:[45]),
            .init(id:"9-2",kind:.play,title:"Сыграй A2",text:"Сыграй открытую пятую струну.",icon:"mic.fill",expectedNotes:["A2"],hint:"Пятая струна — A2."),
            .init(id:"9-3",kind:.listen,title:"Шестая струна E",text:"Послушай открытую шестую струну.",icon:"ear.fill",referenceMIDIs:[40]),
            .init(id:"9-4",kind:.play,title:"Сыграй E2",text:"Сыграй открытую шестую струну.",icon:"mic.fill",expectedNotes:["E2"],hint:"Шестая струна — E2."),
            .init(id:"9-5",kind:.play,title:"Три толстые струны",text:"Сыграй шестую, пятую и четвёртую струны по очереди.",icon:"mic.fill",expectedNotes:["E2","A2","D3"],hint:"Порядок: E2, A2, D3.")
        ]),
        .init(id: 10, title: "Босс: все струны", tasks: [
            .init(id:"10-1",kind:.info,title:"Финальное испытание",text:"Сыграй все шесть открытых струн подряд. Подсказок в испытании не будет.",icon:"crown.fill"),
            .init(id:"10-2",kind:.play,title:"От толстой к тонкой",text:"Сыграй струны от шестой к первой.",icon:"mic.fill",expectedNotes:["E2","A2","D3","G3","B3","E4"],hint:"Порядок: E2, A2, D3, G3, B3, E4."),
            .init(id:"10-3",kind:.play,title:"От тонкой к толстой",text:"Сыграй струны от первой к шестой.",icon:"mic.fill",expectedNotes:["E4","B3","G3","D3","A2","E2"],hint:"Порядок: E4, B3, G3, D3, A2, E2."),
            .init(id:"10-4",kind:.play,title:"Три струны на слух",text:"Сыграй три струны, которые приложение покажет по очереди.",icon:"mic.fill",expectedNotes:["A2","D3","B3"],hint:"Слушай и повторяй каждую ноту по очереди.")
        ], isBoss: true)
    ]

    static func task(_ id: String, _ kind: AcademyTaskKind, _ title: String, _ text: String,
                     icon: String = "music.note", image: String? = nil, notes: [String] = [], midi: [Int] = [],
                     choices: [String] = [], correct: Int = 0, hint: String = "", beats: Int = 8) -> AcademyTask {
        AcademyTask(id: id, kind: kind, title: title, text: text, icon: icon, imagePlaceholder: image,
                    referenceMIDIs: midi, expectedNotes: notes, choices: choices,
                    correctChoice: correct, hint: hint, beatCount: beats)
    }

    static let worldTwo: [AcademyLesson] = [
        .init(id:1,title:"Лады и пальцы",tasks:[
            task("2-1-1",.info,"Что такое лад","Лады — металлические полоски на грифе. Нажимай струну между ними.",icon:"rectangle.split.3x1"),
            task("2-1-2",.info,"Номера пальцев","Указательный — 1, средний — 2, безымянный — 3, мизинец — 4.",icon:"hand.point.up.left.fill"),
            task("2-1-3",.info,"Считаем лады","Первый лад находится ближе всего к головке грифа.",icon:"number"),
            task("2-1-4",.question,"Проверь себя","Каким пальцем обычно прижимают ноту на втором ладу в простом упражнении?",icon:"checkmark.circle.fill",choices:["Указательным","Средним","Мизинцем"],correct:1)
        ]),
        .init(id:2,title:"Как прижимать струну",tasks:[
            task("2-2-1",.info,"Кончик пальца","Прижимай струну кончиком пальца рядом с металлическим ладом.",icon:"hand.point.up.fill",image:"Изображение 2.2 · Как прижимать струну"),
            task("2-2-2",.info,"Избегай дребезга","Не ставь палец далеко от лада и не заваливай его на соседние струны.",icon:"hand.raised.fill"),
            task("2-2-3",.listen,"Чисто и с дребезгом","Послушай разницу между чистой нотой и дребезжащей струной.",icon:"ear.fill",midi:[64,63]),
            task("2-2-4",.play,"Первая струна, первый лад","Прижми первую струну на первом ладу и сыграй её.",icon:"mic.fill",notes:["F4"],hint:"Поставь указательный палец сразу за первым ладом."),
            task("2-2-5",.play,"Повтори чисто","Сыграй F ещё раз, не касаясь соседних струн.",icon:"mic.fill",notes:["F4"],hint:"Нажми кончиком пальца чуть сильнее и ближе к порожку лада.")
        ]),
        .init(id:3,title:"Первая нота F",tasks:[
            task("2-3-1",.info,"Нота F","Первая струна на первом ладу звучит как F.",icon:"music.note"),
            task("2-3-2",.listen,"Послушай F","Запомни звучание ноты F на первой струне.",icon:"ear.fill",midi:[65]),
            task("2-3-3",.play,"Сыграй F","Прижми первую струну на первом ладу.",icon:"mic.fill",notes:["F4"],hint:"Проверь, что играешь первую струну."),
            task("2-3-4",.play,"E, затем F","Сыграй открытую первую струну, затем F.",icon:"mic.fill",notes:["E4","F4"],hint:"Сначала E открытая, потом F на первом ладу."),
            task("2-3-5",.play,"F, затем E","Повтори последовательность в обратном порядке.",icon:"mic.fill",notes:["F4","E4"],hint:"Начни с прижатой ноты F.")
        ]),
        .init(id:4,title:"Три ноты на первой струне",tasks:[
            task("2-4-1",.info,"E, F и G","На первой струне: E открытая, F на первом ладу, G на третьем.",icon:"list.number"),
            task("2-4-2",.listen,"Послушай три ноты","Услышь, как высота постепенно повышается.",icon:"ear.fill",midi:[64,65,67]),
            task("2-4-3",.play,"Сыграй G","Прижми первую струну на третьем ладу.",icon:"mic.fill",notes:["G4"],hint:"Считай лады от головки грифа."),
            task("2-4-4",.play,"E, F, G","Сыграй три ноты по порядку.",icon:"mic.fill",notes:["E4","F4","G4"],hint:"Открытая, первый лад, третий лад."),
            task("2-4-5",.play,"G, F, E","Сыграй те же ноты в обратном порядке.",icon:"mic.fill",notes:["G4","F4","E4"],hint:"Начни с третьего лада.")
        ]),
        .init(id:5,title:"Три ноты на второй струне",tasks:[
            task("2-5-1",.info,"B, C и D","На второй струне: B открытая, C на первом ладу, D на третьем.",icon:"music.note"),
            task("2-5-2",.listen,"Послушай B, C, D","Запомни звучание трёх соседних нот.",icon:"ear.fill",midi:[59,60,62]),
            task("2-5-3",.play,"B, C, D","Сыграй ноты на второй струне по порядку.",icon:"mic.fill",notes:["B3","C4","D4"],hint:"Открытая струна, первый и третий лады."),
            task("2-5-4",.play,"D, C, B","Повтори последовательность наоборот.",icon:"mic.fill",notes:["D4","C4","B3"],hint:"Начни с третьего лада второй струны."),
            task("2-5-5",.play,"Повтори за приложением","Сыграй C, D, B.",icon:"mic.fill",notes:["C4","D4","B3"],hint:"Слушай каждую ноту перед повтором.")
        ]),
        .init(id:6,title:"Две струны",tasks:[
            task("2-6-1",.info,"Переход между струнами","После ноты на первой струне перенеси правую руку ко второй струне.",icon:"arrow.left.arrow.right"),
            task("2-6-2",.play,"E и B","Сыграй открытую первую, затем открытую вторую струну.",icon:"mic.fill",notes:["E4","B3"],hint:"Первая струна тоньше второй."),
            task("2-6-3",.play,"F и C","Сыграй F на первой струне и C на второй.",icon:"mic.fill",notes:["F4","C4"],hint:"Обе ноты находятся на первом ладу."),
            task("2-6-4",.play,"G и D","Сыграй G на первой струне и D на второй.",icon:"mic.fill",notes:["G4","D4"],hint:"Обе ноты находятся на третьем ладу."),
            task("2-6-5",.play,"Чередуй струны","Сыграй E, F, B, C.",icon:"mic.fill",notes:["E4","F4","B3","C4"],hint:"Не торопись при переходе между струнами.")
        ]),
        .init(id:7,title:"Ровный ритм",tasks:[
            task("2-7-1",.info,"Что делает метроном","Метроном помогает играть равномерно и не ускоряться.",icon:"metronome"),
            task("2-7-2",.listen,"Темп 60 BPM","Послушай ровные удары метронома.",icon:"ear.fill",midi:[76,76,76,76]),
            task("2-7-3",.beat,"Открытая E — 8 ударов","Играй первую открытую струну вместе с восемью ударами.",icon:"metronome",beats:8,hint:"Начинай ноту одновременно с каждым ударом."),
            task("2-7-4",.beat,"Нота F — 8 ударов","Играй F на первом ладу в темпе метронома.",icon:"metronome",beats:8,hint:"Сохраняй одинаковые интервалы между ударами."),
            task("2-7-5",.beat,"Чередуй E и F","Меняй открытую E и F на каждый удар.",icon:"metronome",beats:8,hint:"Меняй положение пальца, не сбивая пульс.")
        ]),
        .init(id:8,title:"Первая мелодия",tasks:[
            task("2-8-1",.info,"Мелодия","Мелодия — это последовательность отдельных нот, сыгранных по порядку.",icon:"music.note.list"),
            task("2-8-2",.listen,"Послушай мелодию","Услышь движение E, F, G, F, E.",icon:"ear.fill",midi:[64,65,67,65,64]),
            task("2-8-3",.play,"Сыграй мелодию","Повтори E, F, G, F, E на первой струне.",icon:"mic.fill",notes:["E4","F4","G4","F4","E4"],hint:"Сначала сыграй медленно."),
            task("2-8-4",.beat,"Мелодия под метроном","Повтори ту же мелодию под ровный пульс.",icon:"metronome",beats:8,hint:"Сосредоточься на ровном темпе.")
        ]),
        .init(id:9,title:"Мелодия из четырёх нот",tasks:[
            task("2-9-1",.info,"Добавляем D","Нота D находится на третьем ладу второй струны.",icon:"plus.circle.fill"),
            task("2-9-2",.listen,"Послушай фразу","Услышь короткую мелодию из нот E, F, G и D.",icon:"ear.fill",midi:[64,65,67,62]),
            task("2-9-3",.play,"Первые четыре ноты","Сыграй E, F, G, D.",icon:"mic.fill",notes:["E4","F4","G4","D4"],hint:"D играется на второй струне."),
            task("2-9-4",.play,"Вторая фраза","Повтори D, G, F, E.",icon:"mic.fill",notes:["D4","G4","F4","E4"],hint:"Не спеши при переходе на вторую струну."),
            task("2-9-5",.play,"Вся мелодия","Соедини обе фразы без остановки.",icon:"mic.fill",notes:["E4","F4","G4","D4","D4","G4","F4","E4"],hint:"Сначала отработай каждую фразу отдельно.")
        ]),
        .init(id:10,title:"Босс: мелодия на слух",tasks:[
            task("2-10-1",.listen,"Слушай внимательно","Послушай короткую мелодию два раза. Подсказок не будет.",icon:"ear.fill",midi:[64,65,67,65,62,64]),
            task("2-10-2",.play,"Повтори на слух","Сыграй услышанную последовательность.",icon:"crown.fill",notes:["E4","F4","G4","F4","D4","E4"]),
            task("2-10-3",.beat,"Сыграй в темпе","Повтори мелодию под метроном без остановки.",icon:"metronome",beats:8)
        ],isBoss:true)
    ]

    static let worldThree: [AcademyLesson] = [
        .init(id:1,title:"Третья струна",tasks:[task("3-1-1",.info,"G и A","Третья струна звучит как G открытая, A — на втором ладу.",icon:"music.note"),task("3-1-2",.listen,"Послушай G и A","Сравни открытую струну и ноту на втором ладу.",icon:"ear.fill",midi:[55,57]),task("3-1-3",.play,"Сыграй G","Сыграй открытую третью струну.",icon:"mic.fill",notes:["G3"]),task("3-1-4",.play,"Сыграй A","Прижми третью струну на втором ладу.",icon:"mic.fill",notes:["A3"]),task("3-1-5",.play,"G, A, G","Чередуй открытую струну и второй лад.",icon:"mic.fill",notes:["G3","A3","G3"])]),
        .init(id:2,title:"Четвёртая струна",tasks:[task("3-2-1",.info,"D, E и F","Четвёртая струна: D открытая, E на втором ладу, F на третьем.",icon:"music.note"),task("3-2-2",.listen,"Послушай D, E, F","Услышь три ноты четвёртой струны.",icon:"ear.fill",midi:[50,52,53]),task("3-2-3",.play,"D, E, F","Сыграй ноты по возрастанию.",icon:"mic.fill",notes:["D3","E3","F3"]),task("3-2-4",.play,"F, E, D","Сыграй ноты в обратном порядке.",icon:"mic.fill",notes:["F3","E3","D3"]),task("3-2-5",.play,"Повтори фразу","Повтори D, F, E, D.",icon:"mic.fill",notes:["D3","F3","E3","D3"])]),
        .init(id:3,title:"Переходы между струнами",tasks:[task("3-3-1",.info,"Соседние струны","Меняй струну небольшим движением правой руки, не задевая соседние.",icon:"arrow.left.arrow.right"),task("3-3-2",.play,"D и G","Сыграй открытую четвёртую и открытую третью струну.",icon:"mic.fill",notes:["D3","G3"]),task("3-3-3",.play,"E и A","Сыграй E на четвёртой и A на пятой струне.",icon:"mic.fill",notes:["E3","A2"]),task("3-3-4",.play,"F, B, D, G","Повтори ноты по очереди на разных струнах.",icon:"mic.fill",notes:["F3","B3","D3","G3"])]),
        .init(id:4,title:"Пятая струна",tasks:[task("3-4-1",.info,"A, B и C","Пятая струна: A открытая, B на втором ладу, C на третьем.",icon:"music.note"),task("3-4-2",.listen,"Послушай A, B, C","Запомни звучание нот пятой струны.",icon:"ear.fill",midi:[45,47,48]),task("3-4-3",.play,"A, B, C","Сыграй ноты по порядку.",icon:"mic.fill",notes:["A2","B2","C3"]),task("3-4-4",.play,"C, B, A","Повтори в обратном порядке.",icon:"mic.fill",notes:["C3","B2","A2"])]),
        .init(id:5,title:"Шестая струна",tasks:[task("3-5-1",.info,"E, F и G","Шестая струна: E открытая, F на первом ладу, G на третьем.",icon:"music.note"),task("3-5-2",.listen,"Послушай E, F, G","Услышь три ноты самой толстой струны.",icon:"ear.fill",midi:[40,41,43]),task("3-5-3",.play,"E, F, G","Сыграй ноты по возрастанию.",icon:"mic.fill",notes:["E2","F2","G2"]),task("3-5-4",.play,"G, F, E","Сыграй ноты обратно.",icon:"mic.fill",notes:["G2","F2","E2"])]),
        .init(id:6,title:"Читаем табулатуру",tasks:[task("3-6-1",.info,"Шесть линий","Каждая линия табулатуры обозначает одну струну гитары.",icon:"text.alignleft"),task("3-6-2",.info,"Цифры и ноль","Цифра показывает лад, а 0 означает открытую струну.",icon:"number"),task("3-6-3",.info,"Слева направо","Ноты табулатуры читают слева направо.",icon:"arrow.right"),task("3-6-4",.play,"Сыграй таб из трёх нот","Повтори ноты E, F, G по подсказанной табулатуре.",icon:"mic.fill",notes:["E4","F4","G4"]),task("3-6-5",.question,"Проверь себя","Что означает цифра 3 на линии второй струны?",icon:"checkmark.circle.fill",choices:["Третий лад второй струны","Третью струну","Три удара"],correct:0)]),
        .init(id:7,title:"Играем по табам",tasks:[task("3-7-1",.info,"Следуй за цифрами","Сначала найди нужную струну, затем прижми указанный лад.",icon:"text.alignleft"),task("3-7-2",.play,"Таб из четырёх нот","Сыграй E, F, G, F.",icon:"mic.fill",notes:["E4","F4","G4","F4"]),task("3-7-3",.play,"Таб из шести нот","Сыграй E, F, G, A, G, F.",icon:"mic.fill",notes:["E4","F4","G4","A4","G4","F4"]),task("3-7-4",.play,"Таб из восьми нот","Повтори длинную последовательность без остановки.",icon:"mic.fill",notes:["E4","F4","G4","A4","G4","F4","E4","D4"])]),
        .init(id:8,title:"Длинные и короткие ноты",tasks:[task("3-8-1",.info,"Длительность","Ноты могут звучать дольше или короче, сохраняя общий ритм.",icon:"clock"),task("3-8-2",.listen,"Сравни длительности","Послушай длинную ноту и две короткие.",icon:"ear.fill",midi:[64,64,64]),task("3-8-3",.beat,"Одна длинная и две короткие","Сыграй рисунок под метроном.",icon:"metronome",beats:6),task("3-8-4",.beat,"Чередуй длительности","Повтори ритмический рисунок два раза.",icon:"metronome",beats:8)]),
        .init(id:9,title:"Ода к радости: первая часть",tasks:[task("3-9-1",.info,"Знакомая мелодия","Разберём простую мелодию по коротким фразам.",icon:"music.note.list"),task("3-9-2",.listen,"Послушай фразу","Сначала послушай пример первой части.",icon:"ear.fill",midi:[64,64,65,67,67,65,64,62]),task("3-9-3",.play,"Первые четыре ноты","Сыграй E, E, F, G.",icon:"mic.fill",notes:["E4","E4","F4","G4"]),task("3-9-4",.play,"Вторые четыре ноты","Сыграй G, F, E, D.",icon:"mic.fill",notes:["G4","F4","E4","D4"]),task("3-9-5",.beat,"Вся первая часть","Соедини обе фразы под метроном.",icon:"metronome",beats:8)]),
        .init(id:10,title:"Босс: Ода к радости",tasks:[task("3-10-1",.play,"Первая часть","Сыграй первую часть мелодии целиком.",icon:"crown.fill",notes:["E4","E4","F4","G4","G4","F4","E4","D4"]),task("3-10-2",.play,"Вторая часть","Продолжи мелодию по слуху.",icon:"mic.fill",notes:["D4","D4","E4","E4","E4","E4"]),task("3-10-3",.beat,"Вся мелодия","Сыграй обе части под метроном.",icon:"metronome",beats:12)],isBoss:true)
    ]

    static let worldFour: [AcademyLesson] = [
        .init(id:1,title:"Что такое аккорд",tasks:[task("4-1-1",.info,"Несколько нот вместе","Аккорд — это несколько разных нот, звучащих одновременно.",icon:"square.stack.3d.up.fill"),task("4-1-2",.info,"Читаем диаграмму","Вертикальные линии — струны, горизонтальные — лады, точки — пальцы.",icon:"grid"),task("4-1-3",.listen,"Мелодия и аккорд","Послушай отдельные ноты, а затем несколько нот вместе.",icon:"ear.fill",midi:[64,67,71]),task("4-1-4",.question,"Проверь себя","Сколько нот обычно звучит в аккорде?",icon:"checkmark.circle.fill",choices:["Одна","Несколько","Ни одной"],correct:1)]),
        .init(id:2,title:"Аккорд Em",tasks:[task("4-2-1",.info,"Форма Em","Em использует два пальца на соседних струнах второго лада.",icon:"hand.point.up.fill"),task("4-2-2",.play,"Зажми Em","Поставь пальцы и сыграй аккорд.",icon:"mic.fill",hint:"Пальцы должны стоять кончиками, не касаясь соседних струн."),task("4-2-3",.play,"Все шесть струн","Проведи по всем струнам и проверь, что каждая звучит.",icon:"mic.fill",hint:"Ослабь лишнее напряжение в кисти."),task("4-2-4",.play,"Удержи Em","Сохрани форму аккорда и сыграй его ещё раз.",icon:"mic.fill",hint:"Не меняй положение пальцев между ударами.")]),
        .init(id:3,title:"Аккорд Am",tasks:[task("4-3-1",.info,"Форма Am","Am использует три пальца на первых трёх струнах в районе первого и второго ладов.",icon:"hand.point.up.fill"),task("4-3-2",.play,"Зажми Am","Поставь три пальца и сыграй аккорд.",icon:"mic.fill",hint:"Не задевай шестую струну."),task("4-3-3",.play,"Пять струн","Сыграй пять нижних струн, не задевая шестую.",icon:"mic.fill",hint:"Начинай удар с пятой струны."),task("4-3-4",.play,"Удержи Am","Сохрани аккорд и повтори звучание.",icon:"mic.fill")]),
        .init(id:4,title:"Смена Em и Am",tasks:[task("4-4-1",.info,"Меняем аккорд","Сначала поставь общий палец, затем добавь остальные.",icon:"arrow.left.arrow.right"),task("4-4-2",.play,"Em","Сыграй аккорд Em.",icon:"mic.fill"),task("4-4-3",.play,"Am","Переставь пальцы и сыграй Am.",icon:"mic.fill"),task("4-4-4",.play,"Em, Am, Em","Чередуй два знакомых аккорда.",icon:"mic.fill"),task("4-4-5",.beat,"Em и Am в ритме","Играй по четыре ровных удара на каждый аккорд.",icon:"metronome",beats:8)]),
        .init(id:5,title:"Бой: один удар",tasks:[task("4-5-1",.info,"Удар вниз","Бой — это ритмичные движения руки по струнам.",icon:"arrow.down"),task("4-5-2",.listen,"Послушай удар","Услышь один ровный удар по аккорду.",icon:"ear.fill",midi:[52,59,64,67]),task("4-5-3",.beat,"Em на каждый удар","Сыграй Em один раз на каждый удар метронома.",icon:"metronome",beats:4),task("4-5-4",.beat,"Восемь ударов","Повтори восемь одинаковых ударов.",icon:"metronome",beats:8)]),
        .init(id:6,title:"Бой: четыре удара",tasks:[task("4-6-1",.info,"Счёт до четырёх","Считай равномерно: раз, два, три, четыре.",icon:"number"),task("4-6-2",.beat,"Четыре удара Em","Сыграй четыре удара на Em.",icon:"metronome",beats:4),task("4-6-3",.beat,"Четыре удара Am","Сыграй четыре удара на Am.",icon:"metronome",beats:4),task("4-6-4",.beat,"Em и Am","Сыграй четыре удара Em, затем четыре Am.",icon:"metronome",beats:8)]),
        .init(id:7,title:"Аккорд D",tasks:[task("4-7-1",.info,"Форма D","В аккорде D звучат четыре тонкие струны, шестую и пятую не играем.",icon:"hand.point.up.fill"),task("4-7-2",.play,"Зажми D","Поставь три пальца и сыграй аккорд.",icon:"mic.fill",hint:"Следи, чтобы открытые струны не были заглушены."),task("4-7-3",.play,"Четыре тонкие струны","Начни удар с четвёртой струны и сыграй четыре тонкие.",icon:"mic.fill"),task("4-7-4",.play,"Удержи D","Повтори аккорд, сохраняя чистое звучание.",icon:"mic.fill")]),
        .init(id:8,title:"Смена Em и D",tasks:[task("4-8-1",.info,"Общий палец","Найди удобное движение пальца, которое помогает быстро перейти между Em и D.",icon:"arrow.left.arrow.right"),task("4-8-2",.play,"Em, затем D","Сыграй Em и переставь пальцы в D.",icon:"mic.fill"),task("4-8-3",.play,"D, затем Em","Вернись из D в Em.",icon:"mic.fill"),task("4-8-4",.beat,"Em и D в темпе","Чередуй по четыре удара на каждый аккорд.",icon:"metronome",beats:8)]),
        .init(id:9,title:"Песня из двух аккордов",tasks:[task("4-9-1",.info,"Два аккорда","Простую музыкальную фразу можно сыграть, чередуя Em и D.",icon:"music.note.list"),task("4-9-2",.listen,"Послушай последовательность","Услышь Em, затем D.",icon:"ear.fill",midi:[52,59,64,67,50,57,62,66]),task("4-9-3",.beat,"Один круг","Играй по четыре удара на Em и D.",icon:"metronome",beats:8),task("4-9-4",.beat,"Два круга","Повтори последовательность два раза без паузы.",icon:"metronome",beats:16)]),
        .init(id:10,title:"Босс: три аккорда",tasks:[task("4-10-1",.play,"Em, Am, D","Сыграй три аккорда по очереди.",icon:"crown.fill"),task("4-10-2",.beat,"Полный круг","Играй Em ×4, Am ×4, D ×4.",icon:"metronome",beats:12),task("4-10-3",.beat,"Два круга","Повтори последовательность два раза.",icon:"metronome",beats:24),task("4-10-4",.beat,"Без остановок","Сыграй круг ещё раз без подсказок.",icon:"metronome",beats:12)],isBoss:true)
    ]

    static let worldFive: [AcademyLesson] = [
        .init(id:1,title:"Аккорд C",tasks:[task("5-1-1",.info,"Форма C","В C используются три пальца, играют пять струн; шестую не задевают.",icon:"hand.point.up.fill"),task("5-1-2",.play,"Зажми C","Поставь пальцы и сыграй аккорд.",icon:"mic.fill",hint:"Начни удар с пятой струны."),task("5-1-3",.play,"Удержи C","Сохрани форму и добейся чистого звучания.",icon:"mic.fill"),task("5-1-4",.question,"Проверь себя","Какая струна в аккорде C обычно не звучит?",icon:"checkmark.circle.fill",choices:["Шестая","Первая","Третья"],correct:0)]),
        .init(id:2,title:"Аккорд G",tasks:[task("5-2-1",.info,"Форма G","В аккорде G три пальца располагаются на толстых и тонких струнах.",icon:"hand.point.up.fill"),task("5-2-2",.play,"Зажми G","Поставь пальцы и сыграй аккорд.",icon:"mic.fill",hint:"Следи, чтобы пальцы не приглушали соседние струны."),task("5-2-3",.play,"Удержи G","Повтори аккорд, сохраняя положение пальцев.",icon:"mic.fill")]),
        .init(id:3,title:"Смена C и G",tasks:[task("5-3-1",.info,"Двигай пальцы вместе","Старайся переносить форму аккорда одним спокойным движением.",icon:"arrow.left.arrow.right"),task("5-3-2",.play,"C, затем G","Сыграй C и перейди в G.",icon:"mic.fill"),task("5-3-3",.play,"G, затем C","Вернись из G в C.",icon:"mic.fill"),task("5-3-4",.beat,"C и G в ритме","Играй по четыре удара на каждый аккорд.",icon:"metronome",beats:8)]),
        .init(id:4,title:"Бой вниз-вверх",tasks:[task("5-4-1",.info,"Два направления","В этом бою рука движется вниз и вверх через струны.",icon:"arrow.up.arrow.down"),task("5-4-2",.listen,"Послушай бой","Услышь чередование ударов вниз и вверх.",icon:"ear.fill",midi:[52,59,64,67]),task("5-4-3",.beat,"На открытых струнах","Повтори движения под метроном.",icon:"metronome",beats:8),task("5-4-4",.beat,"На Em","Сохраняй тот же ритм на аккорде Em.",icon:"metronome",beats:8),task("5-4-5",.beat,"На C","Повтори бой на аккорде C.",icon:"metronome",beats:8)]),
        .init(id:5,title:"Бой со сменой аккордов",tasks:[task("5-5-1",.info,"Смена на сильную долю","Готовь следующий аккорд заранее и меняй его на начале нового такта.",icon:"arrow.left.arrow.right"),task("5-5-2",.beat,"C и G","Сыграй по четыре удара на C и G.",icon:"metronome",beats:8),task("5-5-3",.beat,"Am и Em","Повтори рисунок на Am и Em.",icon:"metronome",beats:8),task("5-5-4",.beat,"Четыре аккорда","Сыграй C, G, Am, Em по четыре удара.",icon:"metronome",beats:16)]),
        .init(id:6,title:"Приглушение струн",tasks:[task("5-6-1",.info,"Убираем лишний звук","Ладонь или свободный палец может приглушить струны, которые не должны звучать.",icon:"hand.raised.fill"),task("5-6-2",.listen,"Сравни звучание","Послушай аккорд с лишним звоном и более чистый вариант.",icon:"ear.fill",midi:[52,59,64,67]),task("5-6-3",.play,"C без шестой струны","Сыграй C, не задевая шестую струну.",icon:"mic.fill",hint:"Начинай движение медиатора с пятой струны."),task("5-6-4",.question,"Проверь себя","Какой результат обычно чище?",icon:"checkmark.circle.fill",choices:["С приглушением лишних струн","Если задеть все струны всегда","Если не держать аккорд"],correct:0)]),
        .init(id:7,title:"Простой перебор",tasks:[task("5-7-1",.info,"Что такое перебор","При переборе струны звучат по одной, а не одновременно.",icon:"waveform"),task("5-7-2",.listen,"Послушай перебор","Услышь басовую струну и три тонкие струны по очереди.",icon:"ear.fill",midi:[40,52,59,64]),task("5-7-3",.beat,"Перебор на Em","Сыграй бас, затем три тонкие струны в ровном ритме.",icon:"metronome",beats:8),task("5-7-4",.beat,"Перебор на Am","Повтори рисунок на Am.",icon:"metronome",beats:8),task("5-7-5",.beat,"Em и Am","Чередуй перебор на двух аккордах.",icon:"metronome",beats:16)]),
        .init(id:8,title:"Песня: куплет",tasks:[task("5-8-1",.info,"Аккорды куплета","Куплет строится на последовательности Em, C, G, D.",icon:"music.note.list"),task("5-8-2",.listen,"Послушай куплет","Услышь смену четырёх аккордов.",icon:"ear.fill",midi:[52,59,64,67,48,55,60,64]),task("5-8-3",.beat,"Один круг","Сыграй по четыре удара на Em, C, G и D.",icon:"metronome",beats:16),task("5-8-4",.beat,"Два круга","Повтори последовательность два раза.",icon:"metronome",beats:32)]),
        .init(id:9,title:"Песня: припев",tasks:[task("5-9-1",.info,"Аккорды припева","Припев использует последовательность C, G, Am, Em.",icon:"music.note.list"),task("5-9-2",.listen,"Послушай припев","Запомни порядок смены аккордов.",icon:"ear.fill",midi:[48,55,60,64,43,50,55,59]),task("5-9-3",.beat,"Один круг","Сыграй C, G, Am, Em по четыре удара.",icon:"metronome",beats:16),task("5-9-4",.beat,"Два круга","Повтори последовательность без остановки.",icon:"metronome",beats:32)]),
        .init(id:10,title:"Финальный босс: первая песня",tasks:[task("5-10-1",.info,"Куплет и припев","Сначала сыграй куплет, затем без паузы перейди к припеву.",icon:"crown.fill"),task("5-10-2",.beat,"Куплет","Сыграй Em, C, G, D по четыре удара.",icon:"metronome",beats:16),task("5-10-3",.beat,"Припев","Сыграй C, G, Am, Em по четыре удара.",icon:"metronome",beats:16),task("5-10-4",.beat,"Вся песня","Соедини куплет и припев без остановок.",icon:"metronome",beats:32)],isBoss:true)
    ]

    static func lessons(for world: Int) -> [AcademyLesson] {
        switch world {
        case 1: return worldOne
        case 2: return worldTwo
        case 3: return worldThree
        case 4: return worldFour
        case 5: return worldFive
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
                        Text("Пять миров · 50 уроков").font(.caption).foregroundStyle(Color.primary.opacity(0.58))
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
                    Button { selectedWorld = nil } label: { Label("Все миры", systemImage: "chevron.left") }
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
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: 10) {
                            ForEach(1...10, id: \.self) { level in
                                let done = game.completedLevels.contains("\(world)-\(level)")
                                let partial = game.partialLevels.contains("\(world)-\(level)")
                                let open = level <= current || done
                                VStack(spacing: 7) {
                                    Button {
                                        guard open else { return }
                                        selectedLevel = level
                                    } label: {
                                        ZStack {
                                            Circle().fill(done ? worldColor(world).opacity(0.28) : partial ? Color.orange.opacity(0.2) : open ? worldColor(world).opacity(0.15) : Color.gray.opacity(0.12))
                                                .frame(width: level == 10 ? 78 : 66, height: level == 10 ? 78 : 66)
                                            Circle().stroke(done ? worldColor(world) : partial ? .orange : open ? worldColor(world) : Color.gray.opacity(0.25), style: StrokeStyle(lineWidth: 2, dash: done ? [] : [4,3]))
                                                .frame(width: level == 10 ? 78 : 66, height: level == 10 ? 78 : 66)
                                            Image(systemName: level == 10 ? "crown.fill" : done ? "checkmark" : partial ? "arrow.clockwise" : open ? "play.fill" : "lock.fill")
                                                .font(.title3.bold()).foregroundStyle(done ? worldColor(world) : open ? worldColor(world) : .secondary)
                                        }
                                    }.buttonStyle(.plain).disabled(!open)
                                    Text(level == 10 ? "БОСС" : "Урок \(level)").font(.caption2.bold()).foregroundStyle(open ? Color.primary : .secondary)
                                    if done {
                                        HStack(spacing: 1) { ForEach(0..<(game.academyLessonStars["\(world)-\(level)"] ?? 3), id: \.self) { _ in Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(.yellow) } }
                                    } else if level == current { Text("Начать").font(.caption2.bold()).foregroundStyle(worldColor(world)) }
                                }.id(level).frame(width: 80).offset(y: level.isMultiple(of: 2) ? 10 : -6)
                                if level < 10 {
                                    HStack(spacing: 3) { ForEach(0..<4, id: \.self) { _ in Circle().fill(level < current ? worldColor(world) : Color.gray.opacity(0.3)).frame(width: 3, height: 3) } }
                                }
                            }
                        }.padding(.vertical, 12).padding(.horizontal, 4)
                    }
                    .onAppear { DispatchQueue.main.asyncAfter(deadline: .now()+0.15) { proxy.scrollTo(current, anchor: .center) } }
                    .onChange(of: current) { value in withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(value, anchor: .center) } }
                }.padding(12).glassCard()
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

    private var lesson: AcademyLesson { AcademyContent.lessons(for: world)[max(0, min(9, level-1))] }
    private var task: AcademyTask { lesson.tasks[taskIndex] }
    private var isBoss: Bool { lesson.isBoss }
    private var taskProgress: Double { Double(taskIndex) / Double(max(1,lesson.tasks.count)) }
    private let rhythmTimer = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()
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
                    if task.kind == .beat { Text("Удары: \(beatCount)/\(task.beatCount)").font(.caption.bold()).foregroundStyle(AppPalette.ice) }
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
            } else {
                if task.kind == .beat {
                    primaryButton("Начать ритм") { startBeat() }.disabled(tuner.isRunning || beatCount > 0)
                }
                primaryButton(checked ? "Далее" : "Проверить") {
                    if checked { advance() } else { validateAttempt() }
                }.disabled(!checked && capturedNotes.isEmpty && task.kind == .play)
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
        .onReceive(rhythmTimer) { _ in
            guard task.kind == .beat, tuner.isRunning, beatCount < task.beatCount else { return }
            sound.click(accent: beatCount == 0, kind:"Клик", volume:0.65)
        }
        .onDisappear { tuner.stop() }
    }

    private func primaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action:action) { Text(title).font(.headline).frame(maxWidth:.infinity).padding(14) }
            .buttonStyle(.borderedProminent).tint(AppPalette.sage).padding(.horizontal,22)
    }

    private func startMic() {
        capturedNotes=[]; beatCount=0; micWasLoud=false
        if world == 1 && task.id == "5-3" { tuner.chromaticMode=false; tuner.targetMIDINotes=[40] } else { tuner.chromaticMode=true }
        tuner.start()
    }

    private func startBeat() {
        beatCount=0; micWasLoud=false; tuner.chromaticMode=true; tuner.start()
    }

    private func playReference() {
        for (index,midi) in task.referenceMIDIs.enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now()+Double(index)*0.9) { sound.playNote(midi:midi,volume:0.72) }
        }
    }

    private func validateAttempt() {
        if task.kind == .beat {
            success = beatCount >= max(1,task.beatCount-2)
        } else if task.expectedNotes.isEmpty {
            success = !tuner.detectedNote.isEmpty
        } else {
            success = capturedNotes == task.expectedNotes
            if world == 1 && task.id == "5-3" { success = success && abs(tuner.cents) < 15 }
        }
        checked = success
        if !success { attempts += 1; totalMistakes += 1; showHint = attempts >= 2 }
        if success { tuner.stop() }
    }

    private func advance() {
        tuner.stop()
        if taskIndex < lesson.tasks.count-1 {
            taskIndex += 1; attempts=0; capturedNotes=[]; checked=false; success=false; beatCount=0; showHint=false
            if lesson.tasks[taskIndex].kind == .listen { playReference() }
        } else {
            let earned = isBoss ? max(1, 3 - min(2, totalMistakes / 2)) : 3
            game.completeAcademyLesson(world:world,level:level,stars:earned)
            finished=true
            onBack()
        }
    }

    private func leaveLesson() { tuner.stop(); onBack() }
    private func markPartial() { game.markPartial(world:world,level:level); tuner.stop(); onBack() }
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
    @State private var root = "C"
    @State private var selectedNote = "E"
    @State private var showIntervals = false
    @State private var showNoteNames = true
    @AppStorage("ToneGlass.LeftHanded") private var leftHanded = false
    @State private var selectedString: Int? = nil
    private let notes = pitchNames
    private let pitchColors: [Color] = [.red, .orange, .yellow, .green, .mint, .cyan, .blue, .indigo, .purple, .pink, .teal, .brown]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                screenHeader("Визуализатор грифа", "24 ЛАДА · 6 СТРУН")
                HStack {
                    VStack(alignment: .leading, spacing: 5) { Text("Тональность").font(.caption).foregroundStyle(Color.primary.opacity(0.55)); Picker("Тональность", selection: $root) { ForEach(notes, id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu) }
                    VStack(alignment: .leading, spacing: 5) { Text("Выделить ноту").font(.caption).foregroundStyle(Color.primary.opacity(0.55)); Picker("Нота", selection: $selectedNote) { ForEach(notes, id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu) }
                }.padding(12).glassCard()
                Toggle("Показывать интервалы", isOn: $showIntervals).tint(AppPalette.sage)
                Toggle("Показывать названия нот", isOn: $showNoteNames).tint(AppPalette.sage)
                Toggle("Левосторонний гриф", isOn: $leftHanded).tint(AppPalette.sage)
                Picker("Струна", selection: $selectedString) { Text("Все струны").tag(Int?.none); ForEach(0..<6, id: \.self) { Text("Струна \($0+1)").tag(Optional($0)) } }.pickerStyle(.menu)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Гриф · свайпай по горизонтали").font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(spacing: 0) {
                            HStack(spacing: 0) {
                                Text(" ").frame(width: 25)
                                ForEach(0...24, id: \.self) { fret in Text("\(fret)").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.primary.opacity(0.65)).frame(width: 44, height: 22) }
                            }
                            VStack(spacing: 0) {
                                ForEach(leftHanded ? Array(0..<6) : Array((0..<6).reversed()), id: \.self) { string in
                                    if selectedString == nil || selectedString == string {
                                        HStack(spacing: 0) {
                                            Text(["E", "A", "D", "G", "B", "e"][string]).font(.caption2.bold()).foregroundStyle(AppPalette.ice).frame(width: 25)
                                            ForEach(0...24, id: \.self) { fret in
                                                let midi = guitarOpenMIDINotes[string] + fret
                                                let note = notes[midi % 12]
                                                let isRoot = note == root
                                                let isSelected = note == selectedNote
                                                let interval = (midi - (notes.firstIndex(of: root) ?? 0) + 120) % 12
                                                ZStack {
                                                    Rectangle().fill(LinearGradient(colors: [Color(red: 0.42, green: 0.26, blue: 0.15), Color(red: 0.25, green: 0.14, blue: 0.09)], startPoint: .top, endPoint: .bottom))
                                                    if fret > 0 { Rectangle().fill(LinearGradient(colors: [.white.opacity(0.65), .black.opacity(0.55)], startPoint: .leading, endPoint: .trailing)).frame(width: 3).frame(maxWidth: .infinity, alignment: .leading) }
                                                    Rectangle().fill(.white.opacity(string == 0 ? 0.5 : 0.28)).frame(height: string == 0 ? 2.2 : 1.2)
                                                    if isRoot || isSelected || (showIntervals && [3,4,7].contains(interval)) {
                                                        Circle().fill(isRoot ? AppPalette.sage : isSelected ? AppPalette.ice : pitchColors[(midi % 12)]).frame(width: 28, height: 28).overlay(Circle().stroke(.white.opacity(0.65), lineWidth: 0.8))
                                                        Text(isRoot ? "R" : showNoteNames ? note : showIntervals ? "\(interval)" : "•").font(.system(size: 8, weight: .bold)).foregroundStyle(AppPalette.charcoal).minimumScaleFactor(0.7)
                                                    } else if showNoteNames {
                                                        Text(note).font(.system(size: 8, weight: .medium)).foregroundStyle(Color.primary.opacity(0.55))
                                                    }
                                                }.frame(width: 44, height: 36)
                                            }
                                        }
                                    }
                                }
                            }
                        }.padding(7).background(Color(red: 0.13, green: 0.08, blue: 0.055), in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(red: 0.65, green: 0.43, blue: 0.25).opacity(0.55), lineWidth: 1))
                    }
                    HStack(spacing: 12) { Label("Тоника", systemImage: "circle.fill").foregroundStyle(AppPalette.sage); Label("Выбранная нота", systemImage: "circle.fill").foregroundStyle(AppPalette.ice) }.font(.caption2)
                }.padding(13).glassCard()
                Text("Стандартный строй · 6 струн · 24 лада. На экране телефона видно несколько ладов, остальные доступны прокруткой.").font(.caption).foregroundStyle(Color.primary.opacity(0.5))
            }.padding(18)
        }
    }
}

struct TabEditorView: View {
    @StateObject private var game = GameStore.shared
    @State private var tabName = "Мой рифф"
    @State private var cells = Array(repeating: Array(repeating: "–", count: 16), count: 6)
    @State private var cellDurations = Array(repeating: Array(repeating: "1/4", count: 16), count: 6)
    @State private var cellTechniques = Array(repeating: Array(repeating: "Обычная", count: 16), count: 6)
    @State private var undoHistory: [TabSnapshot] = []
    @State private var selectedString = 2
    @State private var selectedFret = "0"
    @State private var selectedColumn = 0
    @State private var selectedDuration = "1/4"
    @State private var selectedTechnique = "Обычная"
    @State private var bpm = 120.0
    private let strings = ["e", "B", "G", "D", "A", "E"]
    private let durations = ["1/4", "1/8", "1/16", "1/8T", "1/16T"]
    private let techniques = ["Обычная", "Bend", "Slide", "Hammer-on", "Pull-off", "Vibrato"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                screenHeader("Редактор табулатур", "СОЗДАЙ СВОЙ РИФФ")
                HStack {
                    TextField("Название табулатуры", text: $tabName).textFieldStyle(.roundedBorder)
                    Button { game.saveTab(name: tabName, cells: cells, durations: cellDurations, techniques: cellTechniques) } label: { Image(systemName: "square.and.arrow.down.fill").padding(11).background(AppPalette.ice, in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(AppPalette.charcoal) }
                }
                HStack {
                    Button { undo() } label: { Label("Отменить", systemImage: "arrow.uturn.backward").padding(11).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)) }.disabled(undoHistory.isEmpty)
                    Button { selectedColumn = 0 } label: { Image(systemName: "backward.end.fill").padding(13).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12)) }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Темп").font(.headline); Spacer(); Text("\(Int(bpm)) BPM").foregroundStyle(AppPalette.ice).monospacedDigit() }
                    Slider(value: $bpm, in: 40...240, step: 1).tint(AppPalette.sage)
                }.padding(14).glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Табулатура").font(.headline); Spacer(); Text("\(cells.first?.count ?? 0) позиций").font(.caption).foregroundStyle(Color.primary.opacity(0.5)) }
                    ScrollView(.horizontal, showsIndicators: false) {
                        VStack(spacing: 5) {
                            HStack(spacing: 3) { Text(" ").frame(width: 20); ForEach(0..<(cells.first?.count ?? 0), id: \.self) { col in Text(col % 4 == 0 ? "\(col / 4 + 1)" : "·").font(.system(size: 9)).frame(width: 29) } }
                            ForEach(0..<6, id: \.self) { string in
                                HStack(spacing: 3) {
                                    Text(strings[string]).font(.caption.bold()).frame(width: 20)
                                    ForEach(0..<(cells[string].count), id: \.self) { col in
                                        Button { selectedString = string; selectedColumn = col; selectedFret = cells[string][col] == "–" ? "0" : cells[string][col] } label: {
                                            Text(cells[string][col]).font(.system(size: 10, weight: .semibold, design: .monospaced)).frame(width: 29, height: 31)
                                                .background((selectedString == string && selectedColumn == col) || (playing && playIndex == col) ? AppPalette.ice.opacity(0.28) : .white.opacity(0.055), in: RoundedRectangle(cornerRadius: 5))
                                        }.buttonStyle(.plain)
                                    }
                                }.overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.22)).frame(height: 1).padding(.leading, 22) }
                            }
                            Rectangle().fill(AppPalette.ice).frame(width: 2, height: 190).offset(x: CGFloat(playing ? playIndex : selectedColumn) * 32 + 11).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    HStack {
                        Button { pushUndo(); cells = cells.map { Array($0.prefix(max(4, $0.count - 4))) }; cellDurations = cellDurations.map { Array($0.prefix(max(4, $0.count - 4))) }; cellTechniques = cellTechniques.map { Array($0.prefix(max(4, $0.count - 4))) }; selectedColumn = min(selectedColumn, (cells.first?.count ?? 1) - 1) } label: { Label("− такт", systemImage: "minus") }.disabled((cells.first?.count ?? 0) <= 4)
                        Spacer()
                        Button { pushUndo(); cells = cells.map { $0 + Array(repeating: "–", count: 4) }; cellDurations = cellDurations.map { $0 + Array(repeating: "1/4", count: 4) }; cellTechniques = cellTechniques.map { $0 + Array(repeating: "Обычная", count: 4) } } label: { Label("+ такт", systemImage: "plus") }
                        Spacer()
                        Button("Очистить") { pushUndo(); cells = cells.map { Array(repeating: "–", count: $0.count) }; cellDurations = cellDurations.map { Array(repeating: "1/4", count: $0.count) }; cellTechniques = cellTechniques.map { Array(repeating: "Обычная", count: $0.count) } }
                    }.font(.caption).buttonStyle(.bordered)
                }.padding(14).glassCard()

                VStack(alignment: .leading, spacing: 12) {
                    Text("Добавить ноту").font(.headline)
                    HStack {
                        Picker("Струна", selection: $selectedString) { ForEach(0..<6, id: \.self) { Text("\(strings[$0]) · \($0 + 1)").tag($0) } }.pickerStyle(.menu)
                        Spacer(); Text("Позиция \(selectedColumn + 1)").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    }
                    HStack {
                        TextField("Лад 0–24", text: $selectedFret).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                        Button("Вставить") { if let fret = Int(selectedFret), (0...24).contains(fret), cells.indices.contains(selectedString), cells[selectedString].indices.contains(selectedColumn) { pushUndo(); cells[selectedString][selectedColumn] = "\(fret)"; cellDurations[selectedString][selectedColumn] = selectedDuration; cellTechniques[selectedString][selectedColumn] = selectedTechnique } }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                        Button { pushUndo(); cells[selectedString][selectedColumn] = "–"; cellDurations[selectedString][selectedColumn] = "1/4"; cellTechniques[selectedString][selectedColumn] = "Обычная" } label: { Image(systemName: "eraser") }.buttonStyle(.bordered)
                    }
                    Text("Длительность").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    HStack { ForEach(durations, id: \.self) { value in Button(value) { selectedDuration = value }.font(.caption.bold()).frame(maxWidth: .infinity).padding(.vertical, 9).background(selectedDuration == value ? AppPalette.ice.opacity(0.22) : .white.opacity(0.05), in: RoundedRectangle(cornerRadius: 9)) } }
                    Text("Приём").font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                    Picker("Приём", selection: $selectedTechnique) { ForEach(techniques, id: \.self) { Text($0) } }.pickerStyle(.menu)
                    Text("Выбрано: \(selectedDuration) · \(selectedTechnique)").font(.caption2).foregroundStyle(AppPalette.ice)
                    Text("В ячейке: \(cellDurations[selectedString][selectedColumn]) · \(cellTechniques[selectedString][selectedColumn])").font(.caption2).foregroundStyle(Color.primary.opacity(0.55))
                    Button("Применить к выбранной ноте") { pushUndo(); cellDurations[selectedString][selectedColumn] = selectedDuration; cellTechniques[selectedString][selectedColumn] = selectedTechnique }.buttonStyle(.bordered)
                }.padding(14).glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Мои табулатуры · \(game.savedTabs.count)").font(.headline)
                    ForEach(game.savedTabs) { tab in
                        HStack { VStack(alignment: .leading) { Text(tab.name); Text(tab.updatedAt.formatted(date: .numeric, time: .shortened)).font(.caption).foregroundStyle(Color.primary.opacity(0.45)) }; Spacer(); Button("Открыть") { tabName = tab.name; cells = tab.cells; let width = tab.cells.first?.count ?? 16; cellDurations = tab.durations ?? Array(repeating: Array(repeating: "1/4", count: width), count: 6); cellTechniques = tab.techniques ?? Array(repeating: Array(repeating: "Обычная", count: width), count: 6); selectedColumn = 0 }; Button(role: .destructive) { game.deleteTab(tab) } label: { Image(systemName: "trash") } }
                            .padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    }
                }.padding(14).glassCard()
            }.padding(18)
        }
    }

    private func pushUndo() { undoHistory.append(TabSnapshot(cells: cells, durations: cellDurations, techniques: cellTechniques)); if undoHistory.count > 30 { undoHistory.removeFirst() } }
    private func undo() { guard let previous = undoHistory.popLast() else { return }; cells = previous.cells; cellDurations = previous.durations; cellTechniques = previous.techniques; selectedColumn = min(selectedColumn, max(0, (cells.first?.count ?? 1) - 1)) }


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
    @State private var selected = 4
    @State private var rootString = 5
    @State private var rootFret = 0
    @State private var directionUp = true
    private let values: [(String, Int, String)] = [
        ("Прима",0,"Та же нота"),("Малая секунда",1,"1 полутон"),("Большая секунда",2,"2 полутона"),
        ("Малая терция",3,"3 полутона"),("Большая терция",4,"4 полутона"),("Чистая кварта",5,"5 полутонов"),
        ("Тритон",6,"6 полутонов"),("Чистая квинта",7,"7 полутонов"),("Малая секста",8,"8 полутонов"),
        ("Большая секста",9,"9 полутонов"),("Малая септима",10,"10 полутонов"),("Большая септима",11,"11 полутонов"),("Октава",12,"12 полутонов")
    ]
    private var rootMIDI: Int { guitarOpenMIDINotes[rootString] + rootFret }
    private var targetMIDI: Int { max(0, rootMIDI + (directionUp ? values[selected].1 : -values[selected].1)) }
    private var targetName: String { pitchNames[targetMIDI % 12] }
    private let stringNames = ["E", "A", "D", "G", "B", "e"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                screenHeader("Библиотека интервалов", "КОНСТРУКТОР")
                VStack(spacing: 8) {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, item in
                        Button { selected = index } label: {
                            HStack { VStack(alignment: .leading, spacing: 3) { Text(item.0).foregroundStyle(Color.primary); Text(item.2).font(.caption).foregroundStyle(Color.primary.opacity(0.55)) }; Spacer(); if selected == index { Image(systemName: "checkmark.circle.fill").foregroundStyle(AppPalette.sage) } }
                                .padding(12).background(selected == index ? AppPalette.ice.opacity(0.15) : .white.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                        }.buttonStyle(.plain)
                    }
                }.padding(14).glassCard().padding(.horizontal, 18)
                VStack(alignment: .leading, spacing: 12) {
                    Text(values[selected].0).font(.title2.bold())
                    Picker("Направление", selection: $directionUp) { Text("Вверх").tag(true); Text("Вниз").tag(false) }.pickerStyle(.segmented)
                    Text("Выбери исходную ноту на грифе").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                    guitarPicker
                    HStack {
                        VStack { Text(pitchNames[rootMIDI % 12]).font(.title2.bold()); Text("Исходная").font(.caption2) }.frame(maxWidth: .infinity).padding(10).background(AppPalette.sage.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                        Image(systemName: "arrow.right").foregroundStyle(AppPalette.ice)
                        VStack { Text(targetName).font(.title2.bold()); Text("Интервал").font(.caption2) }.frame(maxWidth: .infinity).padding(10).background(AppPalette.ice.opacity(0.2), in: RoundedRectangle(cornerRadius: 12))
                    }
                    Text("Расстояние: \(values[selected].1) полутонов · без воспроизведения звука").font(.caption).foregroundStyle(Color.primary.opacity(0.6))
                }.padding(16).glassCard().padding(.horizontal, 18)
            }.padding(.bottom, 20)
        }
    }

    private var guitarPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 5) {
                HStack { Text("Стр.").frame(width: 28); ForEach(0...24, id: \.self) { f in Text("\(f)").font(.system(size: 9)).frame(width: 30) } }
                ForEach((0..<6).reversed(), id: \.self) { string in
                    HStack(spacing: 2) {
                        Text(stringNames[string]).font(.caption.bold()).frame(width: 28)
                        ForEach(0...24, id: \.self) { fret in
                            let midi = guitarOpenMIDINotes[string] + fret
                            let isRoot = string == rootString && fret == rootFret
                            let isTarget = midi % 12 == targetMIDI % 12 && !isRoot
                            Button { rootString = string; rootFret = fret } label: {
                                Circle().fill(isRoot ? AppPalette.sage : (isTarget ? AppPalette.ice : Color.white.opacity(0.07)))
                                    .frame(width: 25, height: 25)
                                    .overlay(Text(isRoot ? "1" : (isTarget ? "2" : "")).font(.system(size: 9, weight: .bold)).foregroundStyle(AppPalette.charcoal))
                            }.buttonStyle(.plain).frame(width: 30)
                        }
                    }.overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.22)).frame(height: 1).padding(.leading, 28) }
                }
            }.padding(8).background(Color(red: 0.19, green: 0.12, blue: 0.09), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct ScalesView: View {
    @State private var root = "C"
    @State private var scale = "Мажор"
    @State private var showNumbers = true
    @State private var showNames = false
    @State private var position = 1
    @State private var sequenceMode = "Вверх"
    @State private var customSequence = "1-3-5-3"
    @State private var practiceIndex = 0
    @State private var practiceActive = false
    @StateObject private var practiceTuner = TunerEngine()
    private let roots = pitchNames
    private let patterns: [String: [Int]] = ["Мажор":[0,2,4,5,7,9,11], "Минор":[0,2,3,5,7,8,10], "Минорная пентатоника":[0,3,5,7,10], "Мажорная пентатоника":[0,2,4,7,9], "Блюзовая гамма":[0,3,5,6,7,10]]
    private let strings = ["E", "A", "D", "G", "B", "e"]
    private var scalePitchClasses: Set<Int> { let base = roots.firstIndex(of: root) ?? 0; return Set((patterns[scale] ?? []).map { (base + $0) % 12 }) }
    private var degreesByPitch: [Int: Int] { let base = roots.firstIndex(of: root) ?? 0; return Dictionary(uniqueKeysWithValues: (patterns[scale] ?? []).enumerated().map { ((base + $0.element) % 12, $0.offset + 1) }) }
    private var degreeSequence: [Int] {
        let count = (patterns[scale] ?? []).count
        switch sequenceMode {
        case "Вниз": return Array((1...max(1,count + 1)).reversed())
        case "Через одну": return [1,3,5,7,2,4,6,8].filter { $0 <= count + 1 }
        case "Своя": return customSequence.split(whereSeparator: { $0 == "-" || $0 == "," || $0.isWhitespace }).compactMap { Int($0) }.filter { $0 >= 1 && $0 <= count + 1 }
        default: return Array(1...max(1,count)) + [count + 1]
        }
    }
    private var sequencePitchClasses: Set<Int> {
        let base = roots.firstIndex(of: root) ?? 0
        let intervals = patterns[scale] ?? []
        return Set(degreeSequence.compactMap { degree in degree == intervals.count + 1 ? base : intervals.indices.contains(degree - 1) ? (base + intervals[degree - 1]) % 12 : nil })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Тренажёр гамм", "ПОЗИЦИИ НА ГРИФЕ")
                Picker("Тип", selection: $scale) { ForEach(patterns.keys.sorted(), id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu)
                Picker("Тональность", selection: $root) { ForEach(roots, id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu)
                HStack { Toggle("Цифры", isOn: $showNumbers); Toggle("Ноты", isOn: $showNames) }.font(.caption)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Последовательность").font(.headline)
                    Picker("Порядок", selection: $sequenceMode) { ForEach(["Вверх", "Вниз", "Через одну", "Своя"], id: \.self) { Text($0).tag($0) } }.pickerStyle(.menu)
                    if sequenceMode == "Своя" { TextField("Например 1-3-5-3", text: $customSequence).textFieldStyle(.roundedBorder) }
                    Text("Ступени: " + degreeSequence.map(String.init).joined(separator: " → ")).font(.caption).foregroundStyle(AppPalette.ice)
                    Button {
                        if practiceActive { practiceTuner.stop(); practiceActive = false }
                        else { practiceIndex = 0; practiceTuner.chromaticMode = true; practiceTuner.start(); practiceActive = true }
                    } label: { Label(practiceActive ? "Остановить практику" : "Начать практику с микрофоном", systemImage: practiceActive ? "stop.fill" : "mic.fill").frame(maxWidth: .infinity).padding(11) }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                    if practiceActive { Text("Сыграй ступень \(degreeSequence.indices.contains(practiceIndex) ? degreeSequence[practiceIndex] : 1). Следующая нота будет принята автоматически.").font(.caption).foregroundStyle(.secondary) }
                    if let error = practiceTuner.errorMessage { Text(error).font(.caption).foregroundStyle(.red) }
                }.padding(14).glassCard()
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text("Позиция").font(.headline); Spacer(); Button { position = max(1, position - 1) } label: { Image(systemName: "chevron.left") }; Text("\(position)").monospacedDigit(); Button { position = min(5, position + 1) } label: { Image(systemName: "chevron.right") } }
                    fretboard
                    Text("Свайпай по грифу, чтобы увидеть следующие лады.").font(.caption2).foregroundStyle(Color.primary.opacity(0.5))
                }.padding(14).glassCard()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Последовательность ступеней").font(.headline)
                    HStack(spacing: 7) {
                        ForEach(Array((patterns[scale] ?? []).enumerated()), id: \.offset) { i, semitone in
                            VStack(spacing: 4) {
                                Text("\(i + 1)").font(.headline).foregroundStyle(Color.primary).frame(width: 31, height: 31).background(scaleColor(i + 1), in: Circle())
                                Text(roots[((roots.firstIndex(of: root) ?? 0) + semitone) % 12]).font(.caption2)
                            }
                        }
                    }
                }.padding(14).glassCard()
            }.padding(18)
        }
        .onReceive(practiceTuner.$detectedNote) { note in
            guard practiceActive, let midi = midiNumber(for: note), !degreeSequence.isEmpty else { return }
            let base = roots.firstIndex(of: root) ?? 0
            let expectedDegrees = degreeSequence.map { degree -> Int in
                let intervals = patterns[scale] ?? []
                return degree == intervals.count + 1 ? base : (base + (intervals.indices.contains(degree - 1) ? intervals[degree - 1] : 0)) % 12
            }
            if expectedDegrees.indices.contains(practiceIndex), midi % 12 == expectedDegrees[practiceIndex] {
                practiceIndex += 1
                if practiceIndex >= expectedDegrees.count { practiceActive = false; practiceTuner.stop() }
            }
        }
        .onDisappear { practiceTuner.stop(); practiceActive = false }
    }

    private var fretboard: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            VStack(spacing: 5) {
                HStack { Text(" ").frame(width: 24); ForEach(0...23, id: \.self) { f in Text("\(f)").font(.system(size: 9)).frame(width: 31) } }
                ForEach((0..<6).reversed(), id: \.self) { string in
                    HStack(spacing: 2) {
                        Text(strings[string]).font(.caption.bold()).frame(width: 24)
                        ForEach(0...23, id: \.self) { fret in
                            let pitch = (guitarOpenMIDINotes[string] + fret) % 12
                            let degree = degreesByPitch[pitch]
                            let inSequence = sequencePitchClasses.contains(pitch)
                            let inWindow = fret >= (position - 1) * 4 && fret <= (position - 1) * 4 + 7
                            ZStack {
                                Circle().fill(degree != nil && inWindow && inSequence ? scaleColor(degree!) : Color.white.opacity(0.025)).frame(width: 27, height: 27)
                                if degree != nil && inWindow && inSequence { Text(showNumbers ? "\(degree!)" : (showNames ? pitchNames[pitch] : "•")).font(.system(size: 9, weight: .bold)).foregroundStyle(Color.primary).minimumScaleFactor(0.6) }
                            }.frame(width: 31)
                        }
                    }.overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.2)).frame(height: 1).padding(.leading, 24) }
                }
            }.padding(8).background(Color(red: 0.19, green: 0.12, blue: 0.09), in: RoundedRectangle(cornerRadius: 12))
        }
    }
    private func scaleColor(_ degree: Int) -> Color {
        [Color(red:0.78,green:0.25,blue:0.31), .orange, .yellow, .green, .blue, .purple, Color.pink][(degree - 1) % 7]
    }
}

struct ProgressionView: View {
    @StateObject private var game = GameStore.shared
    @State private var key = "C"
    @State private var mode = 0
    @State private var selectedRoot = "C"
    @State private var selectedType = ""
    @State private var sequence: [String] = ["", "", "", ""]
    @State private var selectedSlot: Int? = nil
    @State private var generated = "C · Am · F · G"
    private let roots = pitchNames
    private let types = ["", "m", "7", "maj7", "m7", "m7♭5", "dim", "aug", "sus2", "sus4", "6", "9"]
    private let keys = ["C", "G", "D", "A", "E", "F", "A♯"]
    private let degrees: [String:[String]] = ["C":["C","Dm","Em","F","G","Am","Bdim"],"G":["G","Am","Bm","C","D","Em","F♯dim"],"D":["D","Em","F♯m","G","A","Bm","C♯dim"],"A":["A","Bm","C♯m","D","E","F♯m","G♯dim"],"E":["E","F♯m","G♯m","A","B","C♯m","D♯dim"],"F":["F","Gm","Am","A♯","C","Dm","Edim"],"A♯":["A♯","Cm","Dm","D♯","F","Gm","Adim"]]
    private var chosenChord: String { selectedRoot + selectedType }
    private var slotsFull: [String] { sequence.filter { !$0.isEmpty } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                screenHeader("Генератор последовательностей", "АККОРДОВЫЕ ЦЕПОЧКИ")
                Picker("Режим", selection: $mode) { Text("Создать").tag(0); Text("Продолжить мою").tag(1) }.pickerStyle(.segmented)
                if mode == 0 {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Тональность").font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 58))], spacing: 8) {
                            ForEach(keys, id: \.self) { item in
                                Button(item) { key = item }.font(.subheadline.bold()).frame(maxWidth: .infinity).padding(10).background(key == item ? AppPalette.ice : .white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(key == item ? AppPalette.charcoal : Color.primary)
                            }
                        }
                        Button("Сгенерировать последовательность") {
                            let pool = degrees[key] ?? degrees["C"]!
                            let patterns = [[0,4,5,3],[0,5,3,4],[5,3,0,4],[0,3,4,0],[1,4,0,5]]
                            let pattern = patterns.randomElement()!
                            generated = pattern.map { pool[$0] }.joined(separator: " · ")
                            sequence = pattern.map { pool[$0] } + Array(repeating: "", count: 4)
                            selectedSlot = nil
                        }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                    }.padding(15).glassCard()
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
                                generated = slotsFull.joined(separator: " · ")
                                selectedSlot = nil
                            }.buttonStyle(.borderedProminent).tint(AppPalette.sage)
                            Button("Очистить") { sequence = Array(repeating: "", count: max(4, sequence.count)); selectedSlot = nil }.buttonStyle(.bordered)
                        }
                        Text("Нажми на слот, чтобы выделить его. Выбери ноту и тип, затем замени только этот аккорд.").font(.caption).foregroundStyle(.secondary)
                    }.padding(15).glassCard()
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Текущая последовательность").font(.headline)
                    Text(mode == 1 ? slotsFull.joined(separator: " · ") : generated).font(.title3.bold()).foregroundStyle(AppPalette.ice)
                    Button("Сохранить последовательность") {
                        let value = mode == 1 ? slotsFull.joined(separator: " · ") : generated
                        if !value.isEmpty && !game.savedProgressions.contains(value) { game.savedProgressions.insert(value, at: 0) }
                    }.buttonStyle(.bordered)
                    Text("Сохранённые последовательности").font(.headline)
                    ForEach(game.savedProgressions, id: \.self) { item in
                        HStack { Text(item).frame(maxWidth: .infinity, alignment: .leading); Button { generated = item; sequence = item.components(separatedBy: " · "); mode = 1 } label: { Image(systemName: "arrow.uturn.backward") }; Button(role: .destructive) { game.savedProgressions.removeAll { $0 == item } } label: { Image(systemName: "trash") } }.padding(10).background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                    }
                }.padding(15).glassCard()
            }.padding(.horizontal, 18).padding(.bottom, 22)
        }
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
                    NavigationLink { ProfileView() } label: {
                        settingsCard("Профиль", "\(game.level) уровень · \(game.xp) XP · \(game.stars) ⭐", "person.crop.circle.fill")
                    }
                    NavigationLink { SoundMicSettingsView(tuner: tuner) } label: {
                        settingsCard("Звук и микрофон", "Чувствительность и обработка сигнала", "mic.fill")
                    }
                    NavigationLink { GuitarSettingsView(tuner: tuner) } label: {
                        settingsCard("Настройка гитары", "Инструмент, струны и калибровка", "guitars.fill")
                    }
                    NavigationLink {
                        AppearanceSettingsView(theme: $appearanceTheme, size: $interfaceSize, animations: $animationsEnabled)
                    } label: {
                        settingsCard("Внешний вид", "Тема, размер интерфейса и анимации", "paintbrush.pointed.fill")
                    }
                    NavigationLink { AudioOutputSettingsView() } label: {
                        settingsCard("Вывод звука", "Динамик, наушники и Bluetooth", "speaker.wave.2.fill")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Сброс настроек", systemImage: "arrow.counterclockwise").font(.headline)
                        Text("Вернуть параметры приложения к исходным. Прогресс Академии и сохранённые материалы не затрагиваются.")
                            .font(.caption).foregroundStyle(Color.primary.opacity(0.55))
                        Button(role: .destructive) { showReset = true } label: {
                            Text("Сбросить настройки")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Color.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).glassCard()
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Информация", systemImage: "info.circle").font(.headline)
                        Text("Tone Glass · версия 1.0\nГитарный тюнер и музыкальная академия.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).glassCard()
                }.padding(18)
            }
            .background(Color(uiColor: .systemBackground))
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
        Form {
            Section("Чувствительность") {
                Toggle("Автоматическая чувствительность", isOn: $autoSensitivity)
                    .onChange(of: autoSensitivity) { _, value in
                        tuner.automaticSensitivity = value
                        if value { tuner.inputSensitivity = 0.5 }
                    }
                if !autoSensitivity {
                    Slider(value: $inputSensitivity, in: 0...1)
                        .onChange(of: inputSensitivity) { _, value in tuner.inputSensitivity = value }
                    Text("Чувствительность: \(Int(inputSensitivity * 100))%")
                }
                Toggle("Шумоподавление", isOn: $noiseReduction)
                    .onChange(of: noiseReduction) { _, value in tuner.noiseReduction = value }
            }
            Section("Уровень микрофона") {
                HStack { Text("Входной сигнал"); Spacer(); Text("\(Int(tuner.inputLevel * 100))%").monospacedDigit() }
                ProgressView(value: tuner.inputLevel)
            }
        }
        .scrollContentBackground(.hidden).background(Color(uiColor: .systemBackground))
        .navigationTitle("Звук и микрофон").navigationBarTitleDisplayMode(.inline)
        .onAppear { tuner.inputSensitivity = inputSensitivity; tuner.noiseReduction = noiseReduction; tuner.automaticSensitivity = autoSensitivity }
    }
}

struct GuitarSettingsView: View {
    @ObservedObject var tuner: TunerEngine
    @AppStorage("ToneGlass.InstrumentType") private var instrumentType = "Электрогитара"
    @AppStorage("ToneGlass.StringCount") private var stringCount = 6
    @AppStorage("ToneGlass.LeftHanded") private var leftHanded = false
    private var allowedStrings: [Int] { instrumentType == "Бас-гитара" ? [4, 5, 6] : [6, 7, 8, 9] }
    var body: some View {
        Form {
            Section("Инструмент") {
                Picker("Тип инструмента", selection: $instrumentType) {
                    Text("Электрогитара").tag("Электрогитара")
                    Text("Бас-гитара").tag("Бас-гитара")
                }
                .onChange(of: instrumentType) { _, value in
                    stringCount = value == "Бас-гитара" ? 4 : 6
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
        .scrollContentBackground(.hidden).background(Color(uiColor: .systemBackground))
        .navigationTitle("Настройка гитары").navigationBarTitleDisplayMode(.inline)
        .onAppear { if !allowedStrings.contains(stringCount) { stringCount = allowedStrings[0] }; applyTuning() }
    }
    private func applyTuning() {
        let notes: [Int]
        if instrumentType == "Бас-гитара" {
            switch stringCount {
            case 5: notes = [23, 28, 33, 38, 43]
            case 6: notes = [23, 28, 33, 38, 43, 48]
            default: notes = [28, 33, 38, 43]
            }
        } else {
            switch stringCount {
            case 7: notes = [35, 40, 45, 50, 55, 59, 64]
            case 8: notes = [30, 35, 40, 45, 50, 55, 59, 64]
            case 9: notes = [25, 30, 35, 40, 45, 50, 55, 59, 64]
            default: notes = [40, 45, 50, 55, 59, 64]
            }
        }
        tuner.targetMIDINotes = notes
    }
}

struct AppearanceSettingsView: View {
    @Binding var theme: String
    @Binding var size: String
    @Binding var animations: Bool
    var body: some View {
        Form {
            Section("Тема") {
                Picker("Оформление", selection: $theme) {
                    Text("Тёмная").tag("Тёмная")
                    Text("Светлая").tag("Светлая")
                }
                .pickerStyle(.segmented)
            }
            Section("Размер интерфейса") {
                Picker("Размер элементов", selection: $size) {
                    Text("Компактный").tag("Компактный")
                    Text("Обычный").tag("Обычный")
                    Text("Увеличенный").tag("Увеличенный")
                }
            }
            Section("Анимации") { Toggle("Плавные анимации", isOn: $animations) }
        }
        .scrollContentBackground(.hidden)
        .background(Color(uiColor: .systemGroupedBackground))
        .foregroundStyle(Color.primary)
        .navigationTitle("Внешний вид").navigationBarTitleDisplayMode(.inline)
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
        .scrollContentBackground(.hidden).background(Color(uiColor: .systemBackground))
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

struct ProfileView: View {
    @StateObject private var game = GameStore.shared
    @AppStorage("ToneGlass.ProfileNickname") private var nickname = "Игрок"
    @AppStorage("ToneGlass.ProfileAvatarColor") private var avatarColor = 0
    @AppStorage("ToneGlass.ProfileCustomAvatarHex") private var customAvatarHex = "#729B79"
    @State private var selectedSection = 0
    @State private var customAvatarColor = Color(red: 0.45, green: 0.61, blue: 0.47)
    @State private var showAcademyReset = false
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
        .background(Color(uiColor: .systemBackground))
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
                    Label("\(game.stars) звёзд", systemImage: "star.fill").foregroundStyle(.yellow)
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
            .padding(.top, 6)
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
