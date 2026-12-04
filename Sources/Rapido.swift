import SwiftUI
import AppKit
import Carbon.HIToolbox

/// «Mañana a las 9:00 · Todos los días»
func resumenInterpretado(_ i: Interpretado) -> String {
    var partes: [String] = []
    if let f = i.fecha { partes.append(cuandoTexto(f)) }
    if i.repeticion != .nunca {
        var r = Recordatorio(titulo: "", fecha: i.fecha ?? Date())
        r.repeticion = i.repeticion
        r.cadaMinutos = i.cadaMinutos
        r.desdeMin = i.desdeMin
        r.hastaMin = i.hastaMin
        partes.append(r.textoRepeticion)
    }
    return partes.joined(separator: " · ")
}

// MARK: - Atajo global ⌥⇧⌘A (no necesita permisos)

@MainActor
final class AtajoRapido {
    static let compartido = AtajoRapido()
    private var ref: EventHotKeyRef?
    private var manejador: EventHandlerRef?

    func activar(_ si: Bool) {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        guard si else { return }
        if manejador == nil {
            var tipo = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
                DispatchQueue.main.async { MainActor.assumeIsolated { PanelRapido.compartido.mostrar() } }
                return noErr
            }, 1, &tipo, nil, &manejador)
        }
        var r: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4641_524F), id: 1)   // «FARO»
        if RegisterEventHotKey(UInt32(kVK_ANSI_A), UInt32(cmdKey | optionKey | shiftKey), id,
                               GetApplicationEventTarget(), 0, &r) == noErr {
            ref = r
        }
    }
}

// MARK: - Barra para escribir un aviso rápido, encima de cualquier app

final class PanelTeclado: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class PanelRapido: NSObject, NSWindowDelegate {
    static let compartido = PanelRapido()
    let texto = Caja("")
    let guardado = Caja<String?>(nil)
    private lazy var panel: PanelTeclado = {
        let p = PanelTeclado(contentRect: NSRect(x: 0, y: 0, width: 620, height: 120),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.delegate = self
        p.contentView = NSHostingView(rootView: VistaRapida(texto: texto, guardado: guardado))
        return p
    }()

    func mostrar() {
        texto.valor = ""
        guardado.valor = nil
        let pantalla = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? NSScreen.main
        if let f = pantalla?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: f.midX - 310, y: f.maxY - f.height * 0.28))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func cerrar() { panel.orderOut(nil) }

    func guardar() {
        let t = texto.valor.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, guardado.valor == nil else { return }
        let i = Interprete.leer(t)
        var r = Recordatorio.nuevo()
        r.titulo = i.titulo.isEmpty ? t : i.titulo
        if let f = i.fecha { r.fecha = f }
        r.repeticion = i.repeticion
        r.cadaMinutos = i.cadaMinutos
        r.desdeMin = i.desdeMin
        r.hastaMin = i.hastaMin
        Almacen.shared.agregar(r)
        guardado.valor = "\(r.titulo) · \(resumenInterpretado(Interpretado(titulo: r.titulo, fecha: r.fecha, repeticion: r.repeticion, cadaMinutos: r.cadaMinutos, desdeMin: r.desdeMin, hastaMin: r.hastaMin)))"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { [weak self] in self?.cerrar() }
    }

    // Al hacer clic fuera, se cierra.
    nonisolated func windowDidResignKey(_ notification: Notification) {
        MainActor.assumeIsolated { if guardado.valor == nil { cerrar() } }
    }
}

struct VistaRapida: View {
    @ObservedObject var texto: Caja<String>
    @ObservedObject var guardado: Caja<String?>
    @FocusState private var foco: Bool

    var body: some View {
        let i = Interprete.leer(texto.valor)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: guardado.valor == nil ? "bell.badge.fill" : "checkmark.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(guardado.valor == nil ? marca : .green)
                TextField("", text: $texto.valor, prompt: Text("Mañana a las 9 llamar al banco"))
                    .textFieldStyle(.plain)
                    .font(.system(size: 24))
                    .focused($foco)
                    .onSubmit { PanelRapido.compartido.guardar() }
                    .disabled(guardado.valor != nil)
            }
            Group {
                if let g = guardado.valor {
                    Text("Guardado: \(g)")
                } else if texto.valor.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text("Escribe el aviso como lo dirías · Intro para guardar · Esc para cerrar")
                } else if i.entendido {
                    Text("«\(i.titulo.isEmpty ? "Aviso" : i.titulo)» · \(resumenInterpretado(i))")
                } else {
                    Text("«\(texto.valor)» · sin hora: sonará en 15 minutos")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.leading, 38)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .frame(width: 620)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .onAppear { foco = true }
        .onExitCommand { PanelRapido.compartido.cerrar() }
        .onChange(of: guardado.valor) { _, v in if v == nil { foco = true } }
    }
}
