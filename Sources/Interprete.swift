import Foundation

/// Lo que se entiende de una frase como «mañana a las 9 llamar al banco».
struct Interpretado: Equatable {
    var titulo: String
    var fecha: Date?
    var repeticion: Repeticion = .nunca
    var cadaMinutos: Int?
    var desdeMin: Int?
    var hastaMin: Int?
    /// ¿Se encontró alguna fecha, hora o repetición?
    var entendido: Bool { fecha != nil || repeticion != .nunca }
}

/// Entiende fechas, horas y repeticiones escritas en español corriente.
enum Interprete {
    private static let numeros: [String: Int] = [
        "un": 1, "una": 1, "uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5, "seis": 6, "siete": 7,
        "ocho": 8, "nueve": 9, "diez": 10, "once": 11, "doce": 12, "quince": 15, "veinte": 20,
        "treinta": 30, "cuarenta y cinco": 45, "cuarenta": 40,
    ]
    private static let N = #"(\d{1,3}|cuarenta y cinco|un|una|uno|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce|quince|veinte|treinta|cuarenta)"#
    private static let H = #"(\d{1,2}|una|dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez|once|doce)"#
    private static let dias = ["domingo": 1, "lunes": 2, "martes": 3, "miercoles": 4, "jueves": 5, "viernes": 6, "sabado": 7]
    private static let meses = ["enero": 1, "febrero": 2, "marzo": 3, "abril": 4, "mayo": 5, "junio": 6, "julio": 7,
                                "agosto": 8, "septiembre": 9, "setiembre": 9, "octubre": 10, "noviembre": 11, "diciembre": 12]

    private static func numero(_ s: String?) -> Int? {
        guard let s else { return nil }
        return Int(s) ?? numeros[s]
    }

    /// Texto en minúsculas y sin tildes, con la misma longitud que el original (para poder quitar trozos).
    private final class Texto {
        let original: NSString
        var s: NSString
        init(_ t: String) {
            let o = t.precomposedStringWithCanonicalMapping
            var f = ""
            for c in o {
                var x = String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
                if x.utf16.count != String(c).utf16.count { x = String(c) }
                f += x
            }
            original = o as NSString
            s = f as NSString
        }

        /// Busca el patrón; si está, lo quita del texto y devuelve los grupos.
        func tomar(_ patron: String) -> [String?]? {
            guard let re = try? NSRegularExpression(pattern: patron),
                  let m = re.firstMatch(in: s as String, range: NSRange(location: 0, length: s.length)) else { return nil }
            var grupos: [String?] = []
            for i in 0..<m.numberOfRanges {
                let r = m.range(at: i)
                grupos.append(r.location == NSNotFound ? nil : s.substring(with: r))
            }
            s = s.replacingCharacters(in: m.range, with: String(repeating: " ", count: m.range.length)) as NSString
            return grupos
        }

        /// El original sin los trozos quitados.
        var resto: String {
            var u = Array(original as String).map { String($0) }
            let f = Array(s as String).map { String($0) }
            guard u.count == f.count else { return s as String }
            for i in u.indices where f[i] == " " { u[i] = " " }
            return u.joined()
        }
    }

    static func leer(_ frase: String, ahora: Date = Date(), cal: Calendar = .current) -> Interpretado {
        let t = Texto(frase)
        var res = Interpretado(titulo: frase)

        // 1. Cada cierto tiempo: «cada 2 horas», «cada media hora», «cada 45 minutos», y la franja «de 9 a 18».
        if t.tomar(#"\bcada\s+media\s+hora\b"#) != nil {
            res.cadaMinutos = 30
        } else if t.tomar(#"\bcada\s+cuarto\s+de\s+hora\b"#) != nil {
            res.cadaMinutos = 15
        } else if let g = t.tomar(#"\bcada\s+(?:"# + N + #"\s+)?(minutos?|mins?|horas?|h)\b"#) {
            let n = numero(g[1]) ?? 1
            res.cadaMinutos = (g[2]?.hasPrefix("h") == true) ? n * 60 : n
        }
        if res.cadaMinutos != nil {
            res.repeticion = .intervalo
            if let g = t.tomar(#"\b(?:de|desde|entre)\s+(?:las?\s+)?"# + H + #"(?::(\d{2}))?\s*(?:h\s+)?(?:a|hasta|y)\s+(?:las?\s+)?"# + H + #"(?::(\d{2}))?(?:\s*h\b)?"#),
               let a = numero(g[1]), var b = numero(g[3]) {
                let ma = Int(g[2] ?? "") ?? 0, mb = Int(g[4] ?? "") ?? 0
                if b <= a && b <= 12 { b += 12 }
                res.desdeMin = min(a, 23) * 60 + ma
                res.hastaMin = min(b, 23) * 60 + mb
            } else {
                res.desdeMin = 9 * 60
                res.hastaMin = 21 * 60
            }
        }

        // 2. Repeticiones.
        var diaSemana: Int?
        if res.repeticion == .nunca {
            if t.tomar(#"\b(de lunes a viernes|entre semana|(?:los )?dias laborables|cada dia laborable)\b"#) != nil {
                res.repeticion = .lunesAViernes
            } else if t.tomar(#"\b(todos los dias|cada dia|a diario|diariamente)\b"#) != nil {
                res.repeticion = .diario
            } else if let g = t.tomar(#"\b(?:cada|todos los)\s+(lunes|martes|miercoles|jueves|viernes|sabado|domingo)s?\b"#) {
                res.repeticion = .semanal
                diaSemana = dias[g[1] ?? ""]
            } else if t.tomar(#"\b(cada semana|todas las semanas|semanalmente)\b"#) != nil {
                res.repeticion = .semanal
            } else if t.tomar(#"\b(cada mes|todos los meses|mensualmente)\b"#) != nil {
                res.repeticion = .mensual
            }
        }

        // 3. Dentro de un rato: «en 10 minutos», «dentro de 2 horas», «en media hora».
        var exacta: Date?
        if t.tomar(#"\b(?:en|dentro de)\s+media\s+hora\b"#) != nil {
            exacta = ahora.addingTimeInterval(30 * 60)
        } else if let g = t.tomar(#"\b(?:en|dentro de)\s+"# + N + #"\s+(minutos?|mins?|horas?|h|dias?)\b"#), let n = numero(g[1]) {
            let u = g[2] ?? ""
            exacta = u.hasPrefix("d") ? cal.date(byAdding: .day, value: n, to: ahora)
                : ahora.addingTimeInterval(Double(n) * (u.hasPrefix("h") ? 3600 : 60))
        }

        // 4. Parte del día: «de la tarde», «por la mañana», «esta noche».
        var franja: String?
        if let g = t.tomar(#"\b(?:de|por)\s+la\s+(manana|tarde|noche|madrugada)\b"#) { franja = g[1] }
        var dia: Date?
        let hoy = cal.startOfDay(for: ahora)
        if t.tomar(#"\besta\s+(noche|tarde)\b"#).map({ franja = franja ?? $0[1]; return true }) == true { dia = hoy }

        // 5. El día.
        if dia == nil {
            if t.tomar(#"\bpasado\s+manana\b"#) != nil {
                dia = cal.date(byAdding: .day, value: 2, to: hoy)
            } else if t.tomar(#"\bmanana\b"#) != nil {
                dia = cal.date(byAdding: .day, value: 1, to: hoy)
            } else if t.tomar(#"\bhoy\b"#) != nil {
                dia = hoy
            } else if let g = t.tomar(#"\b(?:el\s+)?(\d{1,2})\s+de\s+(enero|febrero|marzo|abril|mayo|junio|julio|agosto|septiembre|setiembre|octubre|noviembre|diciembre)(?:\s+(?:de\s+)?(\d{4}))?\b"#),
                      let d = numero(g[1]), let m = meses[g[2] ?? ""] {
                dia = proximaFecha(dia: d, mes: m, anio: Int(g[3] ?? ""), hoy: hoy, cal: cal)
            } else if let g = t.tomar(#"\b(?:el\s+)?(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"#), let d = numero(g[1]), let m = numero(g[2]) {
                var a = Int(g[3] ?? "")
                if let x = a, x < 100 { a = 2000 + x }
                dia = proximaFecha(dia: d, mes: m, anio: a, hoy: hoy, cal: cal)
            } else if let g = t.tomar(#"\b(?:el\s+|este\s+|el\s+proximo\s+|el\s+que\s+viene\s+)?(lunes|martes|miercoles|jueves|viernes|sabado|domingo)(?:\s+que\s+viene|\s+proximo)?\b"#),
                      let w = dias[g[1] ?? ""] {
                var d = cal.date(byAdding: .day, value: 1, to: hoy)!
                while cal.component(.weekday, from: d) != w { d = cal.date(byAdding: .day, value: 1, to: d)! }
                dia = d
            } else if let g = t.tomar(#"\bel\s+(?:dia\s+)?(\d{1,2})\b"#), let d = numero(g[1]), (1...31).contains(d) {
                let m = cal.component(.month, from: hoy)
                dia = proximaFecha(dia: d, mes: m, anio: nil, hoy: hoy, cal: cal, mesSiguienteSiPaso: true)
            }
        }

        // 6. La hora.
        var hora: (h: Int, m: Int, dudosa: Bool)?
        if t.tomar(#"\b(?:al|a)?\s*mediodia\b"#) != nil {
            hora = (12, 0, false)
        } else if let g = t.tomar(#"\ba\s+las?\s+"# + H + #"(?:[:.](\d{2})|\s+y\s+(media|cuarto|\d{1,2})|\s+menos\s+(cuarto|\d{1,2}))?(?:\s*(?:h|hs|horas)\b)?(?:\s*(am|pm|a\.\s?m\.|p\.\s?m\.))?"#),
                  let h = numero(g[1]) {
            var m = Int(g[2] ?? "") ?? 0
            var hh = h
            if let y = g[3] { m = y == "media" ? 30 : y == "cuarto" ? 15 : (Int(y) ?? 0) }
            if let menos = g[4] { m = 60 - (menos == "cuarto" ? 15 : (Int(menos) ?? 0)); hh -= 1 }
            hora = resolver(hh, m, marca: g[5], franja: franja)
        } else if let g = t.tomar(#"\b(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.\s?m\.|p\.\s?m\.)"#), let h = numero(g[1]) {
            hora = resolver(h, Int(g[2] ?? "") ?? 0, marca: g[3], franja: franja)
        } else if let g = t.tomar(#"\b(\d{1,2}):(\d{2})\b"#), let h = numero(g[1]) {
            hora = resolver(h, Int(g[2] ?? "") ?? 0, marca: nil, franja: franja)
        } else if let f = franja {
            hora = (f == "manana" ? 9 : f == "tarde" ? 17 : f == "noche" ? 21 : 6, 0, false)
        }

        // 7. Juntar todo.
        if res.repeticion == .intervalo, let cada = res.cadaMinutos {
            var r = Recordatorio(titulo: "", fecha: ahora.addingTimeInterval(Double(cada) * 60))
            r.repeticion = .intervalo
            r.cadaMinutos = cada
            r.desdeMin = res.desdeMin
            r.hastaMin = res.hastaMin
            res.fecha = Almacen.encajar(r, desde: ahora.addingTimeInterval(Double(cada) * 60), cal: cal)
        } else if let exacta {
            res.fecha = cal.date(bySetting: .second, value: 0, of: exacta) ?? exacta
        } else if dia != nil || hora != nil || res.repeticion != .nunca {
            if let w = diaSemana, dia == nil {
                var d = hoy
                while cal.component(.weekday, from: d) != w { d = cal.date(byAdding: .day, value: 1, to: d)! }
                dia = d
            }
            var h = hora ?? (9, 0, false)
            if let d = dia {
                if h.dudosa && h.h >= 1 && h.h <= 6 { h.h += 12 }   // «el lunes a las 5» → por la tarde
                res.fecha = cal.date(bySettingHour: h.h, minute: h.m, second: 0, of: d)
                if diaSemana != nil, let f = res.fecha, f <= ahora {
                    res.fecha = cal.date(byAdding: .day, value: 7, to: f)
                }
            } else {
                // Sin día: hoy si aún no ha pasado (probando también por la tarde), si no mañana.
                var opciones = [h.h]
                if h.dudosa && h.h < 12 && res.repeticion == .nunca { opciones.append(h.h + 12) }
                let candidatas = opciones.compactMap { cal.date(bySettingHour: $0, minute: h.m, second: 0, of: hoy) }
                res.fecha = candidatas.first { $0 > ahora }
                    ?? cal.date(byAdding: .day, value: 1, to: candidatas[0])
            }
        }

        res.titulo = limpiar(t.resto)
        return res
    }

    /// Hora con «de la tarde», «pm», etc. «dudosa» si podría ser de mañana o de tarde.
    private static func resolver(_ h: Int, _ m: Int, marca: String?, franja: String?) -> (h: Int, m: Int, dudosa: Bool) {
        var h = h
        let pm = marca?.hasPrefix("p") == true || franja == "tarde" || (franja == "noche" && h >= 6)
        let am = marca?.hasPrefix("a") == true || franja == "manana" || franja == "madrugada"
        if pm && h < 12 { h += 12 }
        if (am || franja == "noche") && h == 12 { h = 0 }
        let mm = min(max(m, 0), 59)
        return (min(max(h, 0), 23), mm, !pm && !am && franja == nil && h >= 1 && h <= 11)
    }

    private static func proximaFecha(dia: Int, mes: Int, anio: Int?, hoy: Date, cal: Calendar, mesSiguienteSiPaso: Bool = false) -> Date? {
        var c = DateComponents()
        c.day = dia
        c.month = mes
        c.year = anio ?? cal.component(.year, from: hoy)
        guard var d = cal.date(from: c), cal.component(.day, from: d) == dia else { return nil }
        if anio == nil && d < hoy {
            d = cal.date(byAdding: mesSiguienteSiPaso ? .month : .year, value: 1, to: d) ?? d
        }
        return d
    }

    /// Quita lo que sobra alrededor del título («recuérdame que…», comas sueltas…).
    private static func limpiar(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        let inicio = #"^(?i)(recu[eé]rdame|recordarme|recordar|av[ií]same|avisarme|que|para|y)\b[\s,:]*"#
        let fin = #"[\s,]*\b(?i)(de|a|el|la|los|las|y|para|que|por|en)$"#
        for _ in 0..<4 {
            t = t.replacingOccurrences(of: inicio, with: "", options: .regularExpression)
            t = t.replacingOccurrences(of: fin, with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters))
        }
        guard let p = t.first else { return "" }
        return p.uppercased() + t.dropFirst()
    }
}
