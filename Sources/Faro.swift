import SwiftUI
import AppKit
import AVFoundation
import EventKit
import ServiceManagement
import WidgetKit

// MARK: - Modelo

enum Repeticion: String, Codable, CaseIterable, Identifiable {
    case nunca, diario, lunesAViernes, semanal, mensual, intervalo
    var id: String { rawValue }
    var nombre: String {
        switch self {
        case .nunca: return "Una sola vez"
        case .diario: return "Todos los días"
        case .lunesAViernes: return "De lunes a viernes"
        case .semanal: return "Cada semana"
        case .mensual: return "Cada mes"
        case .intervalo: return "Cada cierto tiempo"
        }
    }
}

struct Recordatorio: Codable, Identifiable, Equatable {
    var id = UUID()
    var titulo: String
    var nota: String = ""
    var fecha: Date
    var repeticion: Repeticion = .nunca
    var color: Int = 0
    var completado = false
    var pospuestoHasta: Date? = nil
    var esPrueba = false
    // Solo para los que vienen de la app Recordatorios de Apple:
    var appleID: String? = nil
    var listaID: String? = nil
    var listaNombre: String? = nil
    var rgb: [Double]? = nil
    var repiteApple = false
    // Avisos «cada cierto tiempo», solo dentro de una franja del día (minutos desde las 0:00).
    var cadaMinutos: Int? = nil
    var desdeMin: Int? = nil
    var hastaMin: Int? = nil

    /// «Cada 2 h, de 9:00 a 21:00», «Todos los días»…
    var textoRepeticion: String {
        guard repeticion == .intervalo else { return repeticion.nombre }
        let c = cadaMinutos ?? 60
        let cada = c % 60 == 0 ? "\(c / 60) h" : c > 60 ? "\(c / 60) h \(c % 60) min" : "\(c) min"
        func h(_ m: Int) -> String { String(format: "%d:%02d", m / 60, m % 60) }
        return "Cada \(cada), de \(h(desdeMin ?? 9 * 60)) a \(h(hastaMin ?? 21 * 60))"
    }

    var esDeApple: Bool { appleID != nil }
    var sinFecha: Bool { fecha == .distantFuture }
    /// Momento en que debe sonar (si se pospuso, la hora pospuesta).
    var momento: Date { pospuestoHasta ?? fecha }
    var tinte: Color {
        if let c = rgb, c.count >= 3 { return Color(red: c[0], green: c[1], blue: c[2]) }
        return colorDe(color)
    }

    static func nuevo() -> Recordatorio {
        let cal = Calendar.current
        var d = Date().addingTimeInterval(15 * 60)
        let m = cal.component(.minute, from: d)
        d = cal.date(bySetting: .second, value: 0, of: d) ?? d
        d = d.addingTimeInterval(Double((5 - m % 5) % 5) * 60)
        return Recordatorio(titulo: "", fecha: d)
    }
}

struct ListaApple: Identifiable, Hashable {
    let id: String
    let nombre: String
    let rgb: [Double]?
    var color: Color {
        if let c = rgb, c.count >= 3 { return Color(red: c[0], green: c[1], blue: c[2]) }
        return .blue
    }
}

/// Copia "plana" de un EKReminder para pasarla entre hilos.
struct DatoApple: Sendable {
    let id: String
    let titulo: String
    let nota: String
    let fecha: Date?
    let listaID: String
    let listaNombre: String
    let rgb: [Double]?
    let repite: Bool
}

/// Color de marca de Faro (ámbar de faro).
let marca = Color(red: 1.0, green: 0.62, blue: 0.0)

let paleta: [Color] = [.orange, .red, .blue, .green, .purple, .pink, .teal]

func horaCorta(_ d: Date) -> String {
    d == .distantFuture ? "—" : d.formatted(Date.FormatStyle.dateTime.hour().minute().locale(localeES))
}

func faltaTexto(_ d: Date) -> String {
    let s = d.timeIntervalSinceNow
    if s <= 0 { return "Ahora" }
    let min = Int(s / 60)
    if min < 1 { return "En menos de un minuto" }
    if min < 60 { return "Dentro de \(min) min" }
    let h = min / 60, m = min % 60
    if h < 24 { return m == 0 ? "Dentro de \(h) h" : "Dentro de \(h) h \(m) min" }
    return cuandoTexto(d)
}
func colorDe(_ i: Int) -> Color { paleta[((i % paleta.count) + paleta.count) % paleta.count] }

func rgbDe(_ c: CGColor?) -> [Double]? {
    guard let c, let ns = NSColor(cgColor: c)?.usingColorSpace(.sRGB) else { return nil }
    return [Double(ns.redComponent), Double(ns.greenComponent), Double(ns.blueComponent)]
}

let localeES = Locale(identifier: "es_ES")

func cuandoTexto(_ d: Date) -> String {
    if d == .distantFuture { return "Sin fecha" }
    let cal = Calendar.current
    let hora = d.formatted(Date.FormatStyle.dateTime.hour().minute().locale(localeES))
    if cal.isDateInToday(d) { return "Hoy a las \(hora)" }
    if cal.isDateInTomorrow(d) { return "Mañana a las \(hora)" }
    if cal.isDateInYesterday(d) { return "Ayer a las \(hora)" }
    let dia = d.formatted(Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(localeES))
    return dia.prefix(1).uppercased() + dia.dropFirst() + " a las \(hora)"
}

// MARK: - Almacén (guarda los recordatorios y vigila la hora)

@MainActor
final class Almacen: ObservableObject {
    static let shared = Almacen()

    @Published var recordatorios: [Recordatorio] = [] { didSet { guardar() } }
    @Published var activos: [UUID] = []

    // Recordatorios de Apple
    @Published var deApple: [Recordatorio] = [] { didSet { exportarWidget() } }
    @Published var listasApple: [ListaApple] = []
    @Published var accesoApple = EKEventStore.authorizationStatus(for: .reminder)
    @Published var destacados = Set(UserDefaults.standard.stringArray(forKey: "destacadosApple") ?? []) {
        didSet { UserDefaults.standard.set(Array(destacados), forKey: "destacadosApple"); exportarWidget() }
    }
    @Published var listasDestacadas = Set(UserDefaults.standard.stringArray(forKey: "listasDestacadas") ?? []) {
        didSet { UserDefaults.standard.set(Array(listasDestacadas), forKey: "listasDestacadas"); exportarWidget() }
    }
    private var pospuestosApple: [String: Date] = [:]
    private var uuidsApple: [String: UUID] = [:]
    let store = EKEventStore()

    private var timer: Timer?
    private var actividad: NSObjectProtocol?
    private var observador: NSObjectProtocol?
    private let archivo: URL
    private let archivoWidget: URL

    private init() {
        let soporte = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = soporte.appendingPathComponent("Faro", isDirectory: true)
        let viejo = soporte.appendingPathComponent("AlertaRecordatorio", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path), FileManager.default.fileExists(atPath: viejo.path) {
            try? FileManager.default.moveItem(at: viejo, to: dir)   // datos de la versión anterior
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        archivo = dir.appendingPathComponent("recordatorios.json")
        archivoWidget = dir.appendingPathComponent("widget.json")
        if let data = try? Data(contentsOf: archivo),
           let lista = try? JSONDecoder().decode([Recordatorio].self, from: data) {
            recordatorios = lista.filter { !$0.esPrueba }
        }
        if let p = UserDefaults.standard.dictionary(forKey: "pospuestosApple") as? [String: Double] {
            pospuestosApple = p.mapValues { Date(timeIntervalSince1970: $0) }.filter { $0.value > Date() }
        }
        // Evita que macOS "duerma" la app y retrase las alertas.
        actividad = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Vigilar la hora de los recordatorios")
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.revisar() }
        }
        // Si cambias algo en Recordatorios (o llega por iCloud), recargamos.
        observador = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store,
                                                            queue: .main) { _ in
            MainActor.assumeIsolated { Almacen.shared.cargarApple() }
        }
        cargarApple()
        exportarWidget()
    }

    // MARK: Listas que ve la interfaz

    func estaDestacado(_ r: Recordatorio) -> Bool {
        guard let a = r.appleID else { return true }
        return destacados.contains(a) || listasDestacadas.contains(r.listaID ?? "")
    }

    /// Lo que la app vigila: los propios + los de Apple destacados.
    var pendientes: [Recordatorio] {
        (recordatorios.filter { !$0.completado && !$0.esPrueba } + deApple.filter(estaDestacado))
            .sorted { $0.momento < $1.momento }
    }
    var hechos: [Recordatorio] {
        recordatorios.filter { $0.completado }.sorted { $0.fecha > $1.fecha }
    }
    var enAlerta: [Recordatorio] {
        activos.compactMap { id in buscar(id) }
    }
    func deLista(_ id: String) -> [Recordatorio] {
        deApple.filter { $0.listaID == id }
    }
    private func buscar(_ id: UUID) -> Recordatorio? {
        recordatorios.first { $0.id == id } ?? deApple.first { $0.id == id }
    }

    private func guardar() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted]
        if let d = try? enc.encode(recordatorios.filter { !$0.esPrueba }) {
            try? d.write(to: archivo, options: .atomic)
        }
        exportarWidget()
    }

    private func guardarPospuestos() {
        UserDefaults.standard.set(pospuestosApple.mapValues { $0.timeIntervalSince1970 }, forKey: "pospuestosApple")
        exportarWidget()
    }

    /// Guarda una copia ligera de los avisos pendientes para el widget nativo de macOS.
    func exportarWidget() {
        struct ItemWidget: Encodable {
            let id: String
            let titulo: String
            let nota: String
            let momento: Date
            let sinFecha: Bool
            let color: Int
            let rgb: [Double]?
            let listaNombre: String?
        }
        struct InstantaneaWidget: Encodable {
            let actualizado: Date
            let pendientes: [ItemWidget]
        }
        let items = pendientes.prefix(20).map { r in
            ItemWidget(id: r.id.uuidString, titulo: r.titulo, nota: r.nota,
                       momento: r.momento, sinFecha: r.sinFecha, color: r.color,
                       rgb: r.rgb, listaNombre: r.listaNombre)
        }
        let snap = InstantaneaWidget(actualizado: Date(), pendientes: items)
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: archivoWidget, options: .atomic)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Recordatorios de Apple

    var tieneAccesoApple: Bool { accesoApple == .fullAccess }

    func conectarApple() {
        store.requestFullAccessToReminders { _, _ in
            Task { @MainActor in
                let a = Almacen.shared
                a.accesoApple = EKEventStore.authorizationStatus(for: .reminder)
                a.store.reset()
                a.cargarApple()
            }
        }
    }

    func cargarApple() {
        accesoApple = EKEventStore.authorizationStatus(for: .reminder)
        guard tieneAccesoApple else { return }
        listasApple = store.calendars(for: .reminder)
            .map { ListaApple(id: $0.calendarIdentifier, nombre: $0.title, rgb: rgbDe($0.cgColor)) }
            .sorted { $0.nombre.localizedCompare($1.nombre) == .orderedAscending }
        let pred = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        store.fetchReminders(matching: pred) { rems in
            let datos: [DatoApple] = (rems ?? []).map { r in
                DatoApple(id: r.calendarItemIdentifier,
                          titulo: r.title ?? "",
                          nota: r.notes ?? "",
                          fecha: Almacen.fechaDe(r),
                          listaID: r.calendar.calendarIdentifier,
                          listaNombre: r.calendar.title,
                          rgb: rgbDe(r.calendar.cgColor),
                          repite: r.hasRecurrenceRules)
            }
            Task { @MainActor in Almacen.shared.aplicar(datos) }
        }
    }

    /// Hora de aviso de un recordatorio de Apple: su alarma o su fecha (a las 9:00 si no tiene hora).
    nonisolated static func fechaDe(_ r: EKReminder) -> Date? {
        if let alarma = r.alarms?.compactMap(\.absoluteDate).min() { return alarma }
        guard var c = r.dueDateComponents else { return nil }
        if c.hour == nil { c.hour = 9; c.minute = 0 }
        return Calendar.current.date(from: c)
    }

    private func aplicar(_ datos: [DatoApple]) {
        deApple = datos.map { d in
            let uid = uuidsApple[d.id] ?? UUID()
            uuidsApple[d.id] = uid
            var r = Recordatorio(id: uid, titulo: d.titulo, nota: d.nota, fecha: d.fecha ?? .distantFuture)
            r.appleID = d.id
            r.listaID = d.listaID
            r.listaNombre = d.listaNombre
            r.rgb = d.rgb
            r.repiteApple = d.repite
            r.pospuestoHasta = pospuestosApple[d.id]
            return r
        }
        .sorted { $0.momento < $1.momento }
        // Si algo que estaba sonando se completó desde otro sitio, se quita la alerta.
        for id in activos where buscar(id) == nil { quitarActivo(id) }
    }

    func alternarDestacado(_ r: Recordatorio) {
        guard let a = r.appleID else { return }
        if destacados.contains(a) { destacados.remove(a) } else { destacados.insert(a) }
    }

    func alternarListaDestacada(_ id: String) {
        if listasDestacadas.contains(id) { listasDestacadas.remove(id) } else { listasDestacadas.insert(id) }
    }

    private func completarEnApple(_ appleID: String) {
        if let r = store.calendarItem(withIdentifier: appleID) as? EKReminder {
            r.isCompleted = true
            try? store.save(r, commit: true)
        }
        pospuestosApple[appleID] = nil
        guardarPospuestos()
        deApple.removeAll { $0.appleID == appleID }
    }

    // MARK: Acciones

    func agregar(_ r: Recordatorio) {
        var r = r
        r.titulo = r.titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        recordatorios.append(r)
    }

    func actualizar(_ r: Recordatorio) {
        if let i = recordatorios.firstIndex(where: { $0.id == r.id }) { recordatorios[i] = r }
        quitarActivo(r.id)
    }

    /// En los propios borra; en los de Apple solo deja de destacarlo (nunca se borra nada de tu cuenta).
    func borrar(_ id: UUID) {
        if let r = deApple.first(where: { $0.id == id }) {
            if let a = r.appleID { destacados.remove(a) }
        } else {
            recordatorios.removeAll { $0.id == id }
        }
        quitarActivo(id)
    }

    func borrarCompletados() {
        recordatorios.removeAll { $0.completado }
    }

    func revisar() {
        let ahora = Date()
        let propios = recordatorios.filter { !$0.completado && $0.momento <= ahora }
        // De Apple: solo los destacados, y no los muy atrasados (más de 12 h) para no llenarte de avisos viejos.
        let apple = deApple.filter {
            estaDestacado($0) && $0.momento <= ahora
                && ($0.pospuestoHasta != nil || $0.momento > ahora.addingTimeInterval(-12 * 3600))
        }
        let nuevos = (propios + apple).filter { !activos.contains($0.id) }
        guard !nuevos.isEmpty else { return }
        activos.append(contentsOf: nuevos.map(\.id))
        AlertaController.shared.mostrar(nuevos)
    }

    func listo(_ id: UUID) {
        if let r = deApple.first(where: { $0.id == id }), let a = r.appleID {
            completarEnApple(a)
        } else if let i = recordatorios.firstIndex(where: { $0.id == id }) {
            var r = recordatorios[i]
            if r.esPrueba {
                recordatorios.remove(at: i)
            } else {
                r.pospuestoHasta = nil
                if let s = Self.siguiente(r) { r.fecha = s } else { r.completado = true }
                recordatorios[i] = r
            }
        }
        quitarActivo(id)
    }

    func posponer(_ id: UUID, minutos: Int) {
        let hasta = Date().addingTimeInterval(Double(minutos * 60))
        if let i = deApple.firstIndex(where: { $0.id == id }), let a = deApple[i].appleID {
            deApple[i].pospuestoHasta = hasta
            pospuestosApple[a] = hasta
            guardarPospuestos()
        } else if let i = recordatorios.firstIndex(where: { $0.id == id }) {
            recordatorios[i].pospuestoHasta = hasta
        }
        quitarActivo(id)
    }

    /// El círculo de la lista: marca como hecho (o lo reactiva si ya estaba hecho).
    func alternarCompletado(_ id: UUID) {
        if deApple.contains(where: { $0.id == id }) { listo(id); return }
        guard let i = recordatorios.firstIndex(where: { $0.id == id }) else { return }
        if recordatorios[i].completado {
            recordatorios[i].completado = false
            recordatorios[i].pospuestoHasta = nil
        } else {
            listo(id)
        }
    }

    private func quitarActivo(_ id: UUID) {
        activos.removeAll { $0 == id }
        if activos.isEmpty { AlertaController.shared.ocultar() }
    }

    func probar() {
        agregar(Recordatorio(titulo: "Así se verán tus avisos",
                             nota: "Pulsa «Listo» (o la tecla Intro) para cerrar",
                             fecha: Date(), color: 0, esPrueba: true))
        revisar()
    }

    static func siguiente(_ r: Recordatorio) -> Date? {
        let rep = r.repeticion
        guard rep != .nunca else { return nil }
        let cal = Calendar.current
        let ahora = Date()
        // Cada cierto tiempo: contando desde ahora (desde que lo hiciste), dentro de la franja.
        if rep == .intervalo {
            let cada = Double(max(r.cadaMinutos ?? 60, 1)) * 60
            let d = ahora.addingTimeInterval(cada)
            return encajar(r, desde: cal.date(bySetting: .second, value: 0, of: d) ?? d, cal: cal)
        }
        var d = r.fecha
        repeat {
            switch rep {
            case .nunca, .intervalo: return nil
            case .diario: d = cal.date(byAdding: .day, value: 1, to: d)!
            case .lunesAViernes:
                repeat { d = cal.date(byAdding: .day, value: 1, to: d)! } while cal.isDateInWeekend(d)
            case .semanal: d = cal.date(byAdding: .weekOfYear, value: 1, to: d)!
            case .mensual: d = cal.date(byAdding: .month, value: 1, to: d)!
            }
        } while d <= ahora
        return d
    }
}

extension Almacen {
    /// Lleva la fecha a la franja del aviso: si cae antes, al principio de la franja; si cae después, al día siguiente.
    nonisolated static func encajar(_ r: Recordatorio, desde d: Date, cal: Calendar = .current) -> Date {
        let ini = r.desdeMin ?? 0, fin = r.hastaMin ?? 24 * 60 - 1
        let m = cal.component(.hour, from: d) * 60 + cal.component(.minute, from: d)
        let dia = cal.startOfDay(for: d)
        func a(_ dia: Date, _ min: Int) -> Date { cal.date(byAdding: .minute, value: min, to: dia) ?? d }
        if ini <= fin {
            if m < ini { return a(dia, ini) }
            if m > fin { return a(cal.date(byAdding: .day, value: 1, to: dia) ?? dia, ini) }
        } else if m > fin && m < ini {
            return a(dia, ini)   // franja que pasa la medianoche (p. ej. de 22:00 a 6:00)
        }
        return d
    }
}

/// Sustituto de @State (las herramientas de línea de comandos no traen la macro de SwiftUI).
final class Caja<T>: ObservableObject {
    @Published var valor: T
    init(_ v: T) { valor = v }
}


// MARK: - Alerta a pantalla completa

final class VentanaAlerta: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AlertaController {
    static let shared = AlertaController()
    private var ventanas: [NSWindow] = []
    private var timerSonido: Timer?
    private let voz = AVSpeechSynthesizer()

    func mostrar(_ nuevos: [Recordatorio]) {
        if ventanas.isEmpty {
            for pantalla in NSScreen.screens {
                let w = VentanaAlerta(contentRect: pantalla.frame, styleMask: [.borderless],
                                      backing: .buffered, defer: false)
                w.isReleasedWhenClosed = false
                w.level = .screenSaver
                w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
                w.isOpaque = false
                w.backgroundColor = .clear
                w.hasShadow = false

                // Fondo desenfocado (efecto cristal) como el de macOS.
                let fondo = NSVisualEffectView(frame: NSRect(origin: .zero, size: pantalla.frame.size))
                fondo.material = .fullScreenUI
                fondo.blendingMode = .behindWindow
                fondo.state = .active
                fondo.autoresizingMask = [.width, .height]
                let host = NSHostingView(rootView: VistaAlerta().environmentObject(Almacen.shared))
                host.frame = fondo.bounds
                host.autoresizingMask = [.width, .height]
                fondo.addSubview(host)
                w.contentView = fondo

                w.setFrame(pantalla.frame, display: true)
                w.orderFrontRegardless()
                ventanas.append(w)
            }
            ventanas.first?.makeKey()
        }
        NSApp.activate(ignoringOtherApps: true)
        sonar()
        if UserDefaults.standard.object(forKey: "leerEnVoz") as? Bool ?? true { hablar(nuevos) }
        timerSonido?.invalidate()
        timerSonido = Timer.scheduledTimer(withTimeInterval: 6, repeats: true) { _ in
            MainActor.assumeIsolated { AlertaController.shared.sonar() }
        }
    }

    func sonar() {
        let nombre = UserDefaults.standard.string(forKey: "sonido") ?? "Glass"
        if let s = NSSound(named: NSSound.Name(nombre)) {
            s.stop()
            s.play()
        }
    }

    private func hablar(_ rs: [Recordatorio]) {
        let vozES = AVSpeechSynthesisVoice.speechVoices().first { $0.language.hasPrefix("es") }
        for r in rs {
            let u = AVSpeechUtterance(string: "Aviso. \(r.titulo). \(r.nota)")
            u.voice = vozES
            voz.speak(u)
        }
    }

    func ocultar() {
        timerSonido?.invalidate()
        timerSonido = nil
        voz.stopSpeaking(at: .immediate)
        for w in ventanas { w.orderOut(nil); w.close() }
        ventanas.removeAll()
    }
}

struct VistaAlerta: View {
    @EnvironmentObject var almacen: Almacen

    var body: some View {
        let lista = almacen.enAlerta
        ZStack {
            Color.black.opacity(0.1)
            if lista.count <= 1 {
                ForEach(Array(lista.enumerated()), id: \.element.id) { i, r in
                    TarjetaAlerta(r: r, principal: i == 0)
                }
            } else {
                ScrollView {
                    VStack(spacing: 28) {
                        ForEach(Array(lista.enumerated()), id: \.element.id) { i, r in
                            TarjetaAlerta(r: r, principal: i == 0)
                        }
                    }
                    .padding(60)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .ignoresSafeArea()
    }
}

struct TarjetaAlerta: View {
    let r: Recordatorio
    let principal: Bool
    @EnvironmentObject var almacen: Almacen
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        let e = escala
        VStack(spacing: 22 * e) {
            ZStack {
                Circle().fill(r.tinte.gradient)
                Image(systemName: "light.beacon.max.fill")
                    .font(.system(size: 50 * e, weight: .semibold))
                    .foregroundStyle(.white)
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            }
            .frame(width: 108 * e, height: 108 * e)

            Text(r.titulo)
                .font(.system(size: 64 * e, weight: .bold, design: .rounded))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.4)

            if !r.nota.isEmpty {
                Text(r.nota)
                    .font(.system(size: 28 * e))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Text(cuandoTexto(r.momento))
                .font(.system(size: 22 * e, weight: .medium))
                .foregroundStyle(.secondary)

            Button { almacen.listo(r.id) } label: {
                Label("Listo", systemImage: "checkmark")
                    .font(.system(size: 26 * e, weight: .semibold))
                    .frame(minWidth: 260 * e)
                    .padding(.vertical, 8 * e)
            }
            .buttonStyle(.glassProminent)
            .tint(r.tinte)
            .controlSize(.extraLarge)
            .keyboardShortcut(principal ? .defaultAction : nil)
            .padding(.top, 8 * e)

            HStack(spacing: 10 * e) {
                Text("Posponer")
                    .font(.system(size: 18 * e))
                    .foregroundStyle(.secondary)
                ForEach([5, 10, 30], id: \.self) { m in
                    Button("\(m) min") { almacen.posponer(r.id, minutos: m) }
                        .font(.system(size: 18 * e, weight: .medium))
                        .buttonStyle(.glass)
                        .controlSize(.large)
                }
            }
        }
        .padding(.horizontal, 64 * e)
        .padding(.vertical, 52 * e)
        .frame(maxWidth: 960)
        .glassEffect(.regular.tint(r.tinte.opacity(0.12)),
                     in: RoundedRectangle(cornerRadius: 40, style: .continuous))
        .padding(40)
    }
}

// MARK: - Ventana principal

struct Hoja: Identifiable {
    var recordatorio: Recordatorio
    var esNuevo: Bool
    var id: UUID { recordatorio.id }
}

enum Filtro: String, CaseIterable, Identifiable, Hashable {
    case hoy, programados, todos, completados
    var id: String { rawValue }
    var nombre: String {
        switch self {
        case .hoy: return "Hoy"
        case .programados: return "Próximos"
        case .todos: return "Todos"
        case .completados: return "Hechos"
        }
    }
    var icono: String {
        switch self {
        case .hoy: return "sun.max.fill"
        case .programados: return "clock.fill"
        case .todos: return "light.beacon.max.fill"
        case .completados: return "checkmark.seal.fill"
        }
    }
    var color: Color {
        switch self {
        case .hoy: return marca
        case .programados: return .indigo
        case .todos: return .teal
        case .completados: return .gray
        }
    }
}

enum Seleccion: Hashable {
    case filtro(Filtro)
    case lista(String)
}

struct VistaPrincipal: View {
    @EnvironmentObject var almacen: Almacen
    @AppStorage("escala") var escala = 1.0
    @StateObject private var hoja = Caja<Hoja?>(nil)
    @StateObject private var sel = Caja(Seleccion.filtro(.hoy))

    private func esDeHoy(_ r: Recordatorio) -> Bool {
        !r.sinFecha && (Calendar.current.isDateInToday(r.momento) || r.momento < Date())
    }

    private func lista(_ f: Filtro) -> [Recordatorio] {
        switch f {
        case .hoy: return almacen.pendientes.filter(esDeHoy)
        case .programados: return almacen.pendientes.filter { !esDeHoy($0) && !$0.sinFecha }
        case .todos: return almacen.pendientes
        case .completados: return almacen.hechos
        }
    }

    var body: some View {
        NavigationSplitView {
            BarraLateral(sel: $sel.valor, contar: { lista($0).count })
                .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 330)
        } detail: {
            Group {
                switch sel.valor {
                case .filtro(let f): detalle(f)
                case .lista(let id): VistaListaApple(listaID: id)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if sel.valor == .filtro(.completados) && !almacen.hechos.isEmpty {
                        Button { almacen.borrarCompletados() } label: { Label("Borrar completados", systemImage: "trash") }
                            .help("Borrar completados")
                    }
                    Button { almacen.probar() } label: { Label("Probar alerta", systemImage: "bell.badge") }
                        .help("Ver cómo aparece una alerta")
                    Button { crear() } label: { Label("Nuevo aviso", systemImage: "plus") }
                        .keyboardShortcut("n")
                        .help("Nuevo aviso (⌘N)")
                }
            }
        }
        .frame(minWidth: 800, minHeight: 580)
        .tint(marca)
        .containerBackground(.ultraThinMaterial, for: .window)
        .sheet(item: $hoja.valor) { h in
            EditorRecordatorio(borrador: h.recordatorio, esNuevo: h.esNuevo)
                .environmentObject(almacen)
        }
    }

    private func detalle(_ f: Filtro) -> some View {
        let items = lista(f)
        return List {
            Encabezado(titulo: f.nombre, color: f == .completados ? .primary : f.color, cuenta: items.count)
            if f != .completados, let p = almacen.pendientes.first(where: { !$0.sinFecha && $0.momento > Date() }) {
                TarjetaSiguiente(r: p)
            }

            if items.isEmpty {
                ContentUnavailableView {
                    Label(f == .completados ? "Nada completado" : "Todo despejado", systemImage: f.icono)
                } description: {
                    Text(f == .completados ? "Lo que marques como hecho aparecerá aquí."
                                           : "Pulsa + para crear un aviso, o trae recordatorios de Apple con la campana.")
                }
                .listRowSeparator(.hidden)
            } else if f == .hoy || f == .completados {
                filas(items)
            } else {
                ForEach(porDia(items), id: \.0) { dia, grupo in
                    Section {
                        filas(grupo)
                    } header: {
                        Text(nombreDia(dia))
                            .font(.system(size: 16 * escala, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func porDia(_ rs: [Recordatorio]) -> [(Date, [Recordatorio])] {
        let cal = Calendar.current
        let grupos = Dictionary(grouping: rs) { $0.sinFecha ? Date.distantFuture : cal.startOfDay(for: $0.momento) }
        return grupos.keys.sorted().map { ($0, grupos[$0]!) }
    }

    private func nombreDia(_ d: Date) -> String {
        if d == .distantFuture { return "Sin fecha" }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Hoy" }
        if cal.isDateInTomorrow(d) { return "Mañana" }
        let t = d.formatted(Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide).locale(localeES))
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    private func crear() { hoja.valor = Hoja(recordatorio: .nuevo(), esNuevo: true) }

    private func filas(_ lista: [Recordatorio]) -> some View {
        ForEach(lista) { r in
            FilaRecordatorio(r: r) { hoja.valor = Hoja(recordatorio: r, esNuevo: false) }
        }
    }
}

struct Encabezado: View {
    let titulo: String
    let color: Color
    let cuenta: Int
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(titulo)
                .font(.system(size: 34 * escala, weight: .bold, design: .rounded))
                .foregroundStyle(color)
            Spacer()
            Text("\(cuenta)")
                .font(.system(size: 34 * escala, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .listRowSeparator(.hidden)
        .padding(.bottom, 4)
    }
}

// MARK: Barra lateral

struct BarraLateral: View {
    @Binding var sel: Seleccion
    let contar: (Filtro) -> Int
    @EnvironmentObject var almacen: Almacen
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Image(systemName: "light.beacon.max.fill")
                        .font(.system(size: 22 * escala))
                        .foregroundStyle(marca)
                    Text("Faro")
                        .font(.system(size: 24 * escala, weight: .heavy, design: .rounded))
                }
                .padding(.leading, 6)
                .padding(.bottom, 2)
                GlassEffectContainer(spacing: 6) {
                    VStack(spacing: 6) {
                        ForEach(Filtro.allCases) { f in
                            FilaFiltro(f: f, cuenta: contar(f), elegido: sel == .filtro(f))
                                .onTapGesture { withAnimation(.snappy) { sel = .filtro(f) } }
                        }
                    }
                }

                Text("Desde Recordatorios de Apple")
                    .font(.system(size: 13 * escala, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)

                seccionApple
            }
            .padding(12)
        }
    }

    @ViewBuilder private var seccionApple: some View {
        switch almacen.accesoApple {
        case .fullAccess:
            if almacen.listasApple.isEmpty {
                Text("No hay listas en Recordatorios.").foregroundStyle(.secondary).padding(.leading, 6)
            }
            VStack(spacing: 2) {
                ForEach(almacen.listasApple) { l in
                    FilaLista(lista: l, cuenta: almacen.deLista(l.id).count,
                              destacada: almacen.listasDestacadas.contains(l.id),
                              elegida: sel == .lista(l.id))
                        .onTapGesture { withAnimation(.snappy) { sel = .lista(l.id) } }
                }
            }
        case .notDetermined:
            VStack(alignment: .leading, spacing: 10) {
                Label("Trae los recordatorios que ya tienes", systemImage: "checklist")
                    .font(.system(size: 14 * escala, weight: .semibold))
                Text("Elige cuáles quieres ver en grande. No se borra ni se cambia nada de tu cuenta.")
                    .font(.system(size: 12 * escala))
                    .foregroundStyle(.secondary)
                Button("Conectar con Recordatorios") { almacen.conectarApple() }
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
            }
            .padding(14)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        default:
            VStack(alignment: .leading, spacing: 10) {
                Label("Sin permiso para Recordatorios", systemImage: "lock.fill")
                    .font(.system(size: 14 * escala, weight: .semibold))
                Text("Actívalo en Ajustes del Sistema › Privacidad y seguridad › Recordatorios.")
                    .font(.system(size: 12 * escala))
                    .foregroundStyle(.secondary)
                Button("Abrir Ajustes del Sistema") {
                    NSWorkspace.shared.open(URL(string:
                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders")!)
                }
                .buttonStyle(.glass)
            }
            .padding(14)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

struct FilaLista: View {
    let lista: ListaApple
    let cuenta: Int
    let destacada: Bool
    let elegida: Bool
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "list.bullet")
                .font(.system(size: 12 * escala, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26 * escala, height: 26 * escala)
                .background(Circle().fill(lista.color))
            Text(lista.nombre)
                .font(.system(size: 15 * escala))
                .lineLimit(1)
            Spacer()
            if destacada {
                Image(systemName: "bell.fill")
                    .font(.system(size: 11 * escala))
                    .foregroundStyle(.orange)
                    .help("Toda la lista avisa en grande")
            }
            Text("\(cuenta)")
                .font(.system(size: 14 * escala))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .contentShape(RoundedRectangle(cornerRadius: 10))
        .background {
            if elegida {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(lista.color.opacity(0.18))
            }
        }
    }
}

struct Mosaico: View {
    let f: Filtro
    let cuenta: Int
    let elegido: Bool
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        let colorIcono: Color = f == .completados ? .gray : f.color
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Image(systemName: f.icono)
                    .font(.system(size: 13 * escala, weight: .bold))
                    .foregroundStyle(elegido ? colorIcono : .white)
                    .frame(width: 28 * escala, height: 28 * escala)
                    .background(Circle().fill(elegido ? Color.white : colorIcono))
                Spacer()
                Text("\(cuenta)")
                    .font(.system(size: 22 * escala, weight: .bold, design: .rounded))
                    .foregroundStyle(elegido ? .white : .primary)
            }
            Text(f.nombre)
                .font(.system(size: 14 * escala, weight: .semibold))
                .foregroundStyle(elegido ? .white : .secondary)
        }
        .padding(10)
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .glassEffect(elegido ? .regular.tint(colorIcono).interactive() : .regular.interactive(),
                     in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: Una lista de Apple

struct VistaListaApple: View {
    let listaID: String
    @EnvironmentObject var almacen: Almacen
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        let lista = almacen.listasApple.first { $0.id == listaID }
        let items = almacen.deLista(listaID)
        let toda = almacen.listasDestacadas.contains(listaID)
        List {
            Encabezado(titulo: lista?.nombre ?? "Lista", color: lista?.color ?? .blue, cuenta: items.count)

            HStack(spacing: 12) {
                Image(systemName: toda ? "bell.and.waves.left.and.right.fill" : "bell")
                    .font(.system(size: 20 * escala))
                    .foregroundStyle(toda ? .orange : .secondary)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Avisar en grande de toda la lista")
                        .font(.system(size: 16 * escala, weight: .semibold))
                    Text(toda ? "Todos sus recordatorios aparecerán a pantalla completa."
                              : "O elige solo algunos con la campana de cada recordatorio.")
                        .font(.system(size: 13 * escala))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { toda }, set: { _ in almacen.alternarListaDestacada(listaID) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
            }
            .padding(12)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .listRowSeparator(.hidden)
            .padding(.bottom, 6)

            if items.isEmpty {
                ContentUnavailableView("Lista vacía", systemImage: "checkmark.circle",
                                       description: Text("No hay recordatorios pendientes en esta lista."))
                    .listRowSeparator(.hidden)
            } else {
                ForEach(items) { r in FilaRecordatorio(r: r) {} }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }
}

// MARK: Fila

struct FilaRecordatorio: View {
    let r: Recordatorio
    let editar: () -> Void
    @EnvironmentObject var almacen: Almacen
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        let e = escala
        let vencido = !r.completado && !r.sinFecha && r.momento < Date()
        let destacado = almacen.estaDestacado(r)
        let listaEntera = r.esDeApple && almacen.listasDestacadas.contains(r.listaID ?? "")
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(horaCorta(r.momento))
                .font(.system(size: 22 * e, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(vencido ? Color.red : r.tinte)
                .frame(width: 72 * e, alignment: .trailing)
            Rectangle()
                .fill(r.tinte.opacity(0.5))
                .frame(width: 3, height: 34 * e)
                .clipShape(Capsule())
            Button { almacen.alternarCompletado(r.id) } label: {
                Image(systemName: r.completado ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22 * e))
                    .foregroundStyle(r.tinte)
            }
            .buttonStyle(.plain)
            .help(r.completado ? "Marcar como pendiente" : "Marcar como hecho")

            VStack(alignment: .leading, spacing: 3) {
                Text(r.titulo)
                    .font(.system(size: 19 * e))
                    .foregroundStyle(r.completado ? .secondary : .primary)
                if !r.nota.isEmpty {
                    Text(r.nota)
                        .font(.system(size: 14 * e))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 6) {
                    Text(cuandoTexto(r.momento))
                    if r.repeticion != .nunca {
                        Image(systemName: "repeat")
                        Text(r.textoRepeticion)
                    }
                    if r.repiteApple { Image(systemName: "repeat") }
                    if r.pospuestoHasta != nil { Image(systemName: "zzz") }
                    if let l = r.listaNombre {
                        Text("· \(l)").foregroundStyle(r.tinte)
                    }
                }
                .font(.system(size: 14 * e))
                .foregroundStyle(vencido ? .red : .secondary)
            }
            Spacer()
            if r.esDeApple {
                Button { almacen.alternarDestacado(r) } label: {
                    Image(systemName: destacado ? "bell.fill" : "bell")
                        .font(.system(size: 17 * e))
                        .foregroundStyle(destacado ? Color.orange : Color.secondary)
                }
                .buttonStyle(.borderless)
                .disabled(listaEntera)
                .help(listaEntera ? "Toda la lista está destacada"
                      : destacado ? "Dejar de avisar en grande" : "Avisar en grande")
            } else {
                Button(action: editar) {
                    Image(systemName: "info.circle").font(.system(size: 17 * e))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Editar")
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .listRowSeparator(.hidden)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(r.tinte.opacity(0.09))
                .padding(.vertical, 3)
                .padding(.horizontal, 8)
        )
        .onTapGesture(count: 2) { if r.esDeApple { almacen.alternarDestacado(r) } else { editar() } }
        .contextMenu {
            if r.esDeApple {
                Button(destacado ? "Dejar de avisar en grande" : "Avisar en grande") { almacen.alternarDestacado(r) }
                    .disabled(listaEntera)
                Button("Marcar como hecho") { almacen.alternarCompletado(r.id) }
            } else {
                Button("Editar…", action: editar)
                Button(r.completado ? "Marcar como pendiente" : "Marcar como hecho") { almacen.alternarCompletado(r.id) }
                Divider()
                Button("Borrar", role: .destructive) { almacen.borrar(r.id) }
            }
        }
    }
}

struct EditorRecordatorio: View {
    @EnvironmentObject var almacen: Almacen
    @Environment(\.dismiss) private var dismiss
    @StateObject private var b: Caja<Recordatorio>
    let esNuevo: Bool

    init(borrador: Recordatorio, esNuevo: Bool) {
        _b = StateObject(wrappedValue: Caja(borrador))
        self.esNuevo = esNuevo
    }

    private var vacio: Bool { b.valor.titulo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Título", text: $b.valor.titulo, prompt: Text(esNuevo ? "Ej.: mañana a las 9 llamar al banco" : "Ej.: Tomar la pastilla"))
                        .font(.title3)
                    if esNuevo, case let i = Interprete.leer(b.valor.titulo), i.entendido, !i.titulo.isEmpty {
                        HStack(spacing: 8) {
                            Image(systemName: "wand.and.stars").foregroundStyle(.tint)
                            Text("«\(i.titulo)» · \(resumenInterpretado(i))")
                                .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                            Spacer()
                            Button("Usar") { aplicar(i) }
                                .buttonStyle(.glassProminent).controlSize(.small)
                        }
                    }
                    TextField("Notas", text: $b.valor.nota, prompt: Text("Opcional"), axis: .vertical)
                        .lineLimit(1...4)
                }
                Section("Cuándo") {
                    DatePicker("Fecha y hora", selection: $b.valor.fecha,
                               displayedComponents: [.date, .hourAndMinute])
                    HStack(spacing: 6) {
                        atajo("+5 min") { Date().addingTimeInterval(5 * 60) }
                        atajo("+15 min") { Date().addingTimeInterval(15 * 60) }
                        atajo("+1 h") { Date().addingTimeInterval(60 * 60) }
                        atajo("Mañana 9:00") {
                            let cal = Calendar.current
                            return cal.date(bySettingHour: 9, minute: 0, second: 0,
                                            of: cal.date(byAdding: .day, value: 1, to: Date())!)!
                        }
                    }
                    Picker("Repetir", selection: $b.valor.repeticion) {
                        ForEach(Repeticion.allCases) { Text($0.nombre).tag($0) }
                    }
                    .onChange(of: b.valor.repeticion) { _, nueva in
                        if nueva == .intervalo {
                            if b.valor.cadaMinutos == nil { b.valor.cadaMinutos = 60 }
                            if b.valor.desdeMin == nil { b.valor.desdeMin = 9 * 60 }
                            if b.valor.hastaMin == nil { b.valor.hastaMin = 21 * 60 }
                        }
                    }
                    if b.valor.repeticion == .intervalo {
                        Picker("Cada", selection: Binding(get: { b.valor.cadaMinutos ?? 60 }, set: { b.valor.cadaMinutos = $0 })) {
                            ForEach([15, 30, 45, 60, 90, 120, 180, 240], id: \.self) { m in
                                Text(m < 60 ? "\(m) minutos" : m % 60 == 0 ? (m == 60 ? "1 hora" : "\(m / 60) horas") : "1 h y media").tag(m)
                            }
                        }
                        HStack {
                            DatePicker("Solo de", selection: horaBinding(\.desdeMin, 9 * 60), displayedComponents: .hourAndMinute)
                            DatePicker("a", selection: horaBinding(\.hastaMin, 21 * 60), displayedComponents: .hourAndMinute)
                        }
                    }
                }
                Section("Color") {
                    HStack(spacing: 12) {
                        ForEach(paleta.indices, id: \.self) { i in
                            Circle()
                                .fill(paleta[i].gradient)
                                .frame(width: 24, height: 24)
                                .padding(3)
                                .overlay(Circle().stroke(paleta[i], lineWidth: b.valor.color == i ? 2 : 0))
                                .contentShape(Circle())
                                .onTapGesture { b.valor.color = i }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)

            HStack {
                if !esNuevo {
                    Button("Borrar", role: .destructive) { almacen.borrar(b.valor.id); dismiss() }
                }
                Spacer()
                Button("Cancelar") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                Button(esNuevo ? "Añadir" : "Guardar") { guardar() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.glassProminent)
                    .disabled(vacio)
            }
            .controlSize(.large)
            .padding(16)
        }
        .frame(width: 480, height: b.valor.repeticion == .intervalo ? 590 : 520)
    }

    private func horaBinding(_ k: WritableKeyPath<Recordatorio, Int?>, _ porDefecto: Int) -> Binding<Date> {
        Binding(get: {
            let m = b.valor[keyPath: k] ?? porDefecto
            return Calendar.current.date(byAdding: .minute, value: m, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        }, set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            b.valor[keyPath: k] = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        })
    }

    private func aplicar(_ i: Interpretado) {
        b.valor.titulo = i.titulo
        if let f = i.fecha { b.valor.fecha = f }
        b.valor.repeticion = i.repeticion
        b.valor.cadaMinutos = i.cadaMinutos
        b.valor.desdeMin = i.desdeMin
        b.valor.hastaMin = i.hastaMin
    }

    private func guardar() {
        var r = b.valor
        r.titulo = r.titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        r.completado = false
        r.pospuestoHasta = nil
        if r.repeticion == .intervalo { r.fecha = Almacen.encajar(r, desde: r.fecha) }
        if esNuevo { almacen.agregar(r) } else { almacen.actualizar(r) }
        dismiss()
    }

    private func atajo(_ t: String, _ f: @escaping () -> Date) -> some View {
        Button(t) {
            let d = f()
            b.valor.fecha = Calendar.current.date(bySetting: .second, value: 0, of: d) ?? d
        }
        .buttonStyle(.glass)
        .controlSize(.small)
    }
}

struct AjustesView: View {
    @AppStorage("escala") var escala = 1.0
    @AppStorage("leerEnVoz") var leerEnVoz = true
    @AppStorage("sonido") var sonido = "Glass"
    @AppStorage("atajoRapido") var atajoRapido = true
    @StateObject private var alIniciar = Caja(SMAppService.mainApp.status == .enabled)

    let sonidos = ["Glass", "Ping", "Hero", "Submarine", "Funk", "Sosumi", "Blow", "Purr"]

    var body: some View {
        Form {
            Section("Texto") {
                LabeledContent("Tamaño: \(Int(escala * 100)) %") {
                    Slider(value: $escala, in: 0.8...1.8, step: 0.1) {
                        EmptyView()
                    } minimumValueLabel: {
                        Image(systemName: "textformat.size.smaller")
                    } maximumValueLabel: {
                        Image(systemName: "textformat.size.larger")
                    }
                }
            }
            Section("Alerta") {
                HStack {
                    Picker("Sonido", selection: $sonido) {
                        ForEach(sonidos, id: \.self) { Text($0).tag($0) }
                    }
                    Button { NSSound(named: NSSound.Name(sonido))?.play() } label: {
                        Image(systemName: "play.fill")
                    }
                    .buttonStyle(.borderless)
                    .help("Escuchar")
                }
                Toggle("Leer el aviso en voz alta", isOn: $leerEnVoz)
            }
            Section {
                Toggle("Crear avisos desde cualquier app con ⌥⇧⌘A", isOn: $atajoRapido)
                    .onChange(of: atajoRapido) { _, si in AtajoRapido.compartido.activar(si) }
            } footer: {
                Text("Se abre una barra donde escribes el aviso como lo dirías: «mañana a las 9 llamar al banco», «cada 2 horas levántate».")
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Abrir al iniciar sesión", isOn: $alIniciar.valor)
                    .onChange(of: alIniciar.valor) { _, activar in
                        do {
                            if activar { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            alIniciar.valor = SMAppService.mainApp.status == .enabled
                        }
                    }
            } footer: {
                Text("La app sigue funcionando aunque cierres la ventana: está en la campana de la barra de menús.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .containerBackground(.ultraThinMaterial, for: .window)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Barra de menús

struct MenuBarra: View {
    @EnvironmentObject var almacen: Almacen
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let p = almacen.pendientes.first {
            Text("Próximo: \(p.titulo)")
            Text(cuandoTexto(p.momento))
        } else {
            Text("Sin avisos pendientes")
        }
        Divider()
        Button("Abrir Faro") {
            openWindow(id: "principal")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Aviso rápido…") { PanelRapido.compartido.mostrar() }
            .keyboardShortcut("a", modifiers: [.command, .option, .shift])
        Button("Probar alerta") { almacen.probar() }
        SettingsLink { Text("Ajustes…") }
        Button("Acerca de Faro") { AcercaDe.compartido.mostrar() }
        Divider()
        Button("Salir") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            Almacen.shared.revisar()
            AtajoRapido.compartido.activar(UserDefaults.standard.object(forKey: "atajoRapido") as? Bool ?? true)
            if CommandLine.arguments.contains("--probar") { Almacen.shared.probar() }
            if CommandLine.arguments.contains("--rapido") { PanelRapido.compartido.mostrar() }
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls where url.scheme == "faro" {
                let partes = url.pathComponents.filter { $0 != "/" }
                switch url.host {
                case "nuevo":
                    PanelRapido.compartido.mostrar()
                case "completar":
                    if let raw = partes.first, let id = UUID(uuidString: raw) {
                        Almacen.shared.listo(id)
                    }
                case "posponer":
                    if let raw = partes.first, let id = UUID(uuidString: raw) {
                        let min = partes.count > 1 ? (Int(partes[1]) ?? 10) : 10
                        Almacen.shared.posponer(id, minutos: min)
                    }
                case "abrir":
                    NSApp.activate(ignoringOtherApps: true)
                    for w in NSApp.windows where w.title == "Faro" {
                        w.makeKeyAndOrderFront(nil)
                    }
                default:
                    break
                }
            }
        }
    }
}

@main
struct FaroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var almacen = Almacen.shared

    init() { Self.migrarAjustes() }

    /// Copia los ajustes de la primera versión (que tenía otro identificador), una sola vez.
    static func migrarAjustes() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "ajustesMigrados") else { return }
        d.set(true, forKey: "ajustesMigrados")
        guard let viejo = UserDefaults(suiteName: "local.alerta-recordatorio") else { return }
        for k in ["destacadosApple", "listasDestacadas", "pospuestosApple", "escala", "leerEnVoz", "sonido"]
        where d.object(forKey: k) == nil {
            if let v = viejo.object(forKey: k) { d.set(v, forKey: k) }
        }
    }

    var body: some Scene {
        Window("Faro", id: "principal") {
            VistaPrincipal().environmentObject(almacen)
        }
        .defaultSize(width: 620, height: 720)
        .commands { ComandosAcercaDe() }
        MenuBarExtra {
            MenuBarra().environmentObject(almacen)
        } label: {
            Image(systemName: almacen.activos.isEmpty ? "bell.fill" : "bell.badge.fill")
        }
        Settings {
            AjustesView()
        }
    }
}

struct FilaFiltro: View {
    let f: Filtro
    let cuenta: Int
    let elegido: Bool
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: f.icono)
                .font(.system(size: 15 * escala, weight: .semibold))
                .foregroundStyle(elegido ? .white : f.color)
                .frame(width: 24 * escala)
            Text(f.nombre)
                .font(.system(size: 16 * escala, weight: elegido ? .semibold : .regular))
                .foregroundStyle(elegido ? .white : .primary)
            Spacer()
            Text("\(cuenta)")
                .font(.system(size: 15 * escala, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(elegido ? .white : .secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .contentShape(Capsule())
        .glassEffect(elegido ? .regular.tint(f.color).interactive() : .regular.interactive(), in: Capsule())
    }
}

struct TarjetaSiguiente: View {
    let r: Recordatorio
    @AppStorage("escala") var escala = 1.0

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "light.beacon.max.fill")
                .font(.system(size: 34 * escala))
                .foregroundStyle(marca)
                .symbolEffect(.pulse)
            VStack(alignment: .leading, spacing: 4) {
                Text("Siguiente aviso")
                    .font(.system(size: 13 * escala, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(r.titulo)
                    .font(.system(size: 24 * escala, weight: .bold, design: .rounded))
                    .lineLimit(2)
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text(faltaTexto(r.momento))
                        .font(.system(size: 16 * escala))
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text(horaCorta(r.momento))
                .font(.system(size: 40 * escala, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(marca)
        }
        .padding(18)
        .glassEffect(.regular.tint(marca.opacity(0.15)), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .listRowSeparator(.hidden)
        .padding(.bottom, 8)
    }
}
