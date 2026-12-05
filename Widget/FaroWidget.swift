import Darwin
import SwiftUI
import WidgetKit

// MARK: - Datos compartidos con Faro.app

struct ItemWidget: Codable, Identifiable {
    let id: String
    let titulo: String
    let nota: String
    let momento: Date
    let sinFecha: Bool
    let color: Int
    let rgb: [Double]?
    let listaNombre: String?

    var tinte: Color {
        if let c = rgb, c.count >= 3 { return Color(red: c[0], green: c[1], blue: c[2]) }
        let paleta: [Color] = [.orange, .red, .blue, .green, .purple, .pink, .teal]
        return paleta[((color % paleta.count) + paleta.count) % paleta.count]
    }
}

struct InstantaneaWidget: Codable {
    let actualizado: Date
    let pendientes: [ItemWidget]
}

private let marcaFaro = Color(red: 1.0, green: 0.62, blue: 0.0)
private let localeES = Locale(identifier: "es_ES")

private func rutaInstantanea() -> URL {
    let home: URL
    if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
        home = URL(fileURLWithPath: String(cString: dir), isDirectory: true)
    } else {
        home = FileManager.default.homeDirectoryForCurrentUser
    }
    return home.appendingPathComponent("Library/Application Support/Faro/widget.json")
}

private func cargarPendientes() -> [ItemWidget] {
    guard let data = try? Data(contentsOf: rutaInstantanea()),
          let snap = try? JSONDecoder().decode(InstantaneaWidget.self, from: data) else {
        return []
    }
    return snap.pendientes
}

private func horaCorta(_ d: Date, sinFecha: Bool) -> String {
    sinFecha ? "—" : d.formatted(Date.FormatStyle.dateTime.hour().minute().locale(localeES))
}

private func diaCorto(_ d: Date, sinFecha: Bool) -> String {
    if sinFecha { return "Sin fecha" }
    let cal = Calendar.current
    if cal.isDateInToday(d) { return "Hoy" }
    if cal.isDateInTomorrow(d) { return "Mañana" }
    if cal.isDateInYesterday(d) { return "Ayer" }
    return d.formatted(Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(localeES))
}

// MARK: - Timeline

struct EntradaFaro: TimelineEntry {
    let date: Date
    let pendientes: [ItemWidget]
}

struct ProveedorFaro: TimelineProvider {
    func placeholder(in context: Context) -> EntradaFaro {
        EntradaFaro(date: Date(), pendientes: [
            ItemWidget(id: UUID().uuidString, titulo: "Llamar al dentista", nota: "", momento: Date().addingTimeInterval(1800), sinFecha: false, color: 0, rgb: nil, listaNombre: nil),
            ItemWidget(id: UUID().uuidString, titulo: "Revisar envío", nota: "", momento: Date().addingTimeInterval(7200), sinFecha: false, color: 2, rgb: nil, listaNombre: nil)
        ])
    }

    func getSnapshot(in context: Context, completion: @escaping (EntradaFaro) -> Void) {
        let lista = cargarPendientes()
        completion(EntradaFaro(date: Date(), pendientes: lista.isEmpty && context.isPreview ? placeholder(in: context).pendientes : lista))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EntradaFaro>) -> Void) {
        let ahora = Date()
        let lista = cargarPendientes()
        let entrada = EntradaFaro(date: ahora, pendientes: lista)

        // Actualizar justo cuando venza el próximo aviso (o como máximo en 15 min).
        var proxima = ahora.addingTimeInterval(15 * 60)
        if let primero = lista.first(where: { !$0.sinFecha && $0.momento > ahora }), primero.momento < proxima {
            proxima = primero.momento.addingTimeInterval(2)
        }
        completion(Timeline(entries: [entrada], policy: .after(proxima)))
    }
}

// MARK: - Vistas del widget

struct VistaFaroWidget: View {
    @Environment(\.widgetFamily) private var familia
    let entrada: EntradaFaro

    var body: some View {
        Group {
            switch familia {
            case .systemSmall:
                vistaPequena
            case .systemMedium:
                vistaMediana
            default:
                vistaGrande
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    // MARK: Pequeño

    private var vistaPequena: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Faro", systemImage: "light.beacon.max.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(marcaFaro)
                Spacer()
                Link(destination: URL(string: "faro://nuevo")!) {
                    Image(systemName: "plus.circle.fill")
                        .font(.callout)
                        .foregroundStyle(marcaFaro)
                }
            }

            if let primero = entrada.pendientes.first {
                Spacer(minLength: 0)
                Text(primero.titulo)
                    .font(.headline)
                    .lineLimit(2)
                if !primero.sinFecha {
                    HStack(spacing: 4) {
                        Text(horaCorta(primero.momento, sinFecha: primero.sinFecha))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(primero.momento <= entrada.date ? .red : marcaFaro)
                        Spacer()
                    }
                    if primero.momento > entrada.date {
                        Text(primero.momento, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("Vencido")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.red)
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    Link(destination: URL(string: "faro://completar/\(primero.id)")!) {
                        Label("Listo", systemImage: "checkmark")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.18), in: Capsule())
                            .foregroundStyle(.green)
                    }
                    Link(destination: URL(string: "faro://posponer/\(primero.id)/10")!) {
                        Text("+10m")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                    Text("Todo al día")
                        .font(.subheadline.weight(.semibold))
                    Text("Sin avisos pendientes")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
        .widgetURL(URL(string: "faro://abrir"))
    }

    // MARK: Mediano

    private var vistaMediana: some View {
        HStack(spacing: 12) {
            // Izquierda: próximo aviso destacado
            VStack(alignment: .leading, spacing: 6) {
                Label("Faro", systemImage: "light.beacon.max.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(marcaFaro)

                if let primero = entrada.pendientes.first {
                    Spacer(minLength: 0)
                    Text(primero.titulo)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(2)
                    if !primero.sinFecha {
                        Text(horaCorta(primero.momento, sinFecha: primero.sinFecha))
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundStyle(primero.momento <= entrada.date ? .red : marcaFaro)
                        Text(primero.momento > entrada.date ? diaCorto(primero.momento, sinFecha: false) : "Vencido")
                            .font(.caption2)
                            .foregroundStyle(primero.momento <= entrada.date ? .red : .secondary)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 6) {
                        Link(destination: URL(string: "faro://completar/\(primero.id)")!) {
                            Label("Listo", systemImage: "checkmark")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.green.opacity(0.18), in: Capsule())
                                .foregroundStyle(.green)
                        }
                        Link(destination: URL(string: "faro://posponer/\(primero.id)/10")!) {
                            Text("+10m")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.secondary.opacity(0.15), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Spacer()
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.green)
                    Text("Todo al día")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            // Derecha: siguientes avisos + botón nuevo
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Próximos (\(entrada.pendientes.count))")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Link(destination: URL(string: "faro://nuevo")!) {
                        Image(systemName: "plus.circle.fill")
                            .font(.callout)
                            .foregroundStyle(marcaFaro)
                    }
                }

                let siguientes = Array(entrada.pendientes.dropFirst().prefix(3))
                if siguientes.isEmpty {
                    Spacer()
                    Text(entrada.pendientes.isEmpty ? "Pulsa + para crear un aviso" : "No hay más avisos")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ForEach(siguientes) { item in
                        filaCompacta(item)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .widgetURL(URL(string: "faro://abrir"))
    }

    // MARK: Grande

    private var vistaGrande: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Faro", systemImage: "light.beacon.max.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(marcaFaro)
                Spacer()
                Text("\(entrada.pendientes.count) pendientes")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Link(destination: URL(string: "faro://nuevo")!) {
                    Label("Nuevo", systemImage: "plus")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(marcaFaro.opacity(0.18), in: Capsule())
                        .foregroundStyle(marcaFaro)
                }
            }

            if let primero = entrada.pendientes.first {
                HStack(spacing: 10) {
                    Circle().fill(primero.tinte).frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(primero.titulo)
                            .font(.headline)
                            .lineLimit(1)
                        if !primero.sinFecha {
                            HStack(spacing: 6) {
                                Text("\(diaCorto(primero.momento, sinFecha: false)) · \(horaCorta(primero.momento, sinFecha: false))")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(primero.momento <= entrada.date ? .red : .secondary)
                                if primero.momento > entrada.date {
                                    Text(primero.momento, style: .relative)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Spacer()
                    Link(destination: URL(string: "faro://completar/\(primero.id)")!) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                    }
                }
                .padding(10)
                .background(marcaFaro.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Divider()

                let resto = Array(entrada.pendientes.dropFirst().prefix(5))
                if resto.isEmpty {
                    Spacer()
                    Text("No hay más avisos programados.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(resto) { item in
                            filaCompacta(item)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Spacer()
                VStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.green)
                    Text("Todo al día")
                        .font(.headline)
                    Text("Tus próximos avisos aparecerán aquí.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            }
        }
        .widgetURL(URL(string: "faro://abrir"))
    }

    private func filaCompacta(_ item: ItemWidget) -> some View {
        HStack(spacing: 6) {
            Link(destination: URL(string: "faro://completar/\(item.id)")!) {
                Image(systemName: "circle")
                    .font(.caption)
                    .foregroundStyle(item.tinte)
            }
            Text(item.titulo)
                .font(.caption)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(horaCorta(item.momento, sinFecha: item.sinFecha))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(!item.sinFecha && item.momento <= entrada.date ? .red : .secondary)
        }
    }
}

// MARK: - Definición del Widget

struct FaroWidget: Widget {
    let kind: String = "io.github.caraya05.faro.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ProveedorFaro()) { entrada in
            VistaFaroWidget(entrada: entrada)
        }
        .configurationDisplayName("Avisos de Faro")
        .description("Consulta tus próximos recordatorios, márcalos como hechos o posponlos desde el escritorio.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct FaroWidgetBundle: WidgetBundle {
    var body: some Widget {
        FaroWidget()
    }
}
