<p align="center">
  <img src="docs/icono.png" width="128" alt="Icono de Faro">
</p>

<h1 align="center">Faro</h1>

<p align="center">
  <b>Avisos que no se te escapan.</b><br>
  Tus recordatorios aparecen a pantalla completa, en letra grande, con sonido y voz, hasta que los atiendes.
</p>

<p align="center">
  <a href="https://github.com/caraya05/faro/releases/latest/download/Faro.zip"><b>⬇︎ Descargar Faro para Mac</b></a>
  · macOS 26 o posterior · Apple silicon e Intel · Gratis y de código abierto
</p>

<p align="center">
  <a href="https://github.com/caraya05/faro/releases/latest"><img src="https://img.shields.io/github/v/release/caraya05/faro?label=versi%C3%B3n&color=orange" alt="Versión"></a>
  <a href="https://github.com/caraya05/faro/releases"><img src="https://img.shields.io/github/downloads/caraya05/faro/total?label=descargas" alt="Descargas"></a>
  <img src="https://img.shields.io/badge/macOS-26%2B-black?logo=apple" alt="macOS 26 o posterior">
  <a href="LICENSE"><img src="https://img.shields.io/badge/licencia-MIT-blue" alt="Licencia MIT"></a>
</p>

<p align="center">
  <img src="docs/alerta.png" width="820" alt="La alerta de Faro a pantalla completa">
</p>

---

## ¿Para quién es?

Para quien **no ve bien o se le pasan** las notificaciones pequeñas de macOS: tomar una medicina, una cita, una llamada importante… Faro no muestra un globito en una esquina: **ocupa toda la pantalla** y no se va hasta que pulsas «Listo» o lo pospones.

## Qué hace

- **Alerta a pantalla completa** con fondo de cristal, título enorme, sonido que se repite y lectura en voz alta.
- **Listo** con un clic (o la tecla Intro) o **posponer** 5, 10 o 30 minutos.
- **Escríbelo como lo dirías**: «mañana a las 9 llamar al banco», «el viernes a las 8 y media de la noche cena con Ana», «en 20 minutos sacar la pizza». Faro entiende el día, la hora y la repetición, y deja el resto como título.
- **Desde cualquier app**: pulsa **⌥⇧⌘A**, escribe el aviso en la barra que aparece y pulsa Intro. No hace falta abrir Faro.
- **Repeticiones**: una vez, todos los días, de lunes a viernes, cada semana, cada mes o **cada cierto tiempo** («cada 2 horas, levántate»), solo dentro de la franja del día que elijas (por ejemplo, de 9:00 a 18:00).
- **Usa los recordatorios que ya tienes** en la app Recordatorios de Apple (y en tu iPhone, por iCloud): eliges con una campana 🔔 cuáles quieres ver en grande, o una lista entera. Al pulsar «Listo» se marcan como hechos también en Recordatorios.
- **Tamaño de letra ajustable** (hasta 180 %), varios sonidos, y se puede abrir al iniciar sesión.
- Vive en la **barra de menús**: sigue avisando aunque cierres la ventana.
- Diseño nativo de macOS con **Liquid Glass**, modo claro y oscuro.

## Instalación

1. [Descarga **Faro.zip**](https://github.com/caraya05/faro/releases/latest/download/Faro.zip) y ábrelo.
2. Arrastra **Faro** a la carpeta **Aplicaciones**.
3. **La primera vez**, macOS dirá que no puede comprobar la app (no está firmada con una cuenta de pago de Apple). Para abrirla:
   - Ve a **Ajustes del Sistema › Privacidad y seguridad**, baja hasta el final y pulsa **«Abrir igualmente»**.
   - O, si prefieres el Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/Faro.app
     ```
   Solo hace falta una vez.

## Cómo se usa

<p align="center">
  <img src="docs/ventana.png" width="640" alt="La ventana de Faro con los avisos de hoy, uno de ellos cada hora de 9:00 a 23:00">
</p>

1. Pulsa **+** (o ⌘N), escribe qué tienes que recordar, elige día y hora y pulsa **Añadir**. Si escribes la fecha en el título («mañana a las 9 llamar al banco»), Faro te la propone: pulsa **Usar**.
   O, desde cualquier app, pulsa **⌥⇧⌘A** y escríbelo ahí.

<p align="center">
  <img src="docs/rapido.png" width="560" alt="La barra rápida de Faro: se escribe «mañana a las 9 llamar al banco» y Faro entiende «Llamar al banco, mañana a las 9:00»">
</p>

2. Pulsa la campana de la barra de herramientas (**Probar alerta**) para ver cómo se verá.
3. Para usar tus recordatorios de Apple: en la barra lateral, **Conectar con Recordatorios** → entra en una lista → pulsa la **campana** de los que quieras en grande, o activa **«Avisar en grande de toda la lista»**.

> Los recordatorios de Apple que llevan más de 12 horas atrasados no saltan (para no llenarte de avisos viejos); solo se muestran en rojo.

## Permisos y privacidad

- **Recordatorios** (opcional): solo si conectas tus listas de Apple. Faro no borra nada de tu cuenta; solo marca como hechos los que tú confirmas.
- **Nada sale de tu Mac**: sin internet, sin cuentas, sin estadísticas ni publicidad. Tus avisos se guardan en `~/Library/Application Support/Faro`.

## Preguntas frecuentes

- **¿Por qué macOS dice que no puede comprobar la app?** Porque no está firmada con una cuenta de desarrollador de pago de Apple (cuesta 99 $ al año). El código está aquí, a la vista. Ábrela una vez con «Abrir igualmente» (ver arriba) y no vuelve a preguntar.
- **¿Cómo la actualizo?** Descarga la versión nueva y reemplaza la app en **Aplicaciones**. Tus datos y ajustes se conservan.
- **¿Cómo la desinstalo?** Arrástrala a la Papelera, o usa [Barrido](https://github.com/caraya05/barrido) para quitarla junto con sus ajustes.
- **¿Funciona con la pantalla bloqueada o con el Mac dormido?** No: Faro avisa mientras usas el Mac. Si estaba dormido, el aviso aparece en cuanto lo despiertas.
- **¿Puedo quitar la voz o el sonido?** Sí, en **Ajustes** (⌘,): elige otro sonido o desactiva «Leer el aviso en voz alta».

## Compilar desde el código

Solo necesitas las herramientas de línea de comandos de Xcode (no hace falta Xcode completo):

```bash
xcode-select --install
git clone https://github.com/caraya05/faro.git
cd faro
./compilar.sh
open build/Faro.app
```

Al subir cambios a `main`, GitHub compila la app y, si la versión de `Info.plist` es nueva, publica esa versión con el `.zip` listo para descargar ([`publicar.yml`](.github/workflows/publicar.yml)). Si activas el hook con `git config core.hooksPath .githooks`, cada `git push` además la compila e instala en `/Applications`.

`./compilar.sh --zip` crea además el `.zip` listo para publicar.

## Más apps de la misma familia

Todas gratis, de código abierto y sin enviar nada a internet.

| | | |
|---|---|---|
| <img src="https://raw.githubusercontent.com/caraya05/barrido/main/docs/icono.png" width="40" alt=""> | [**Barrido**](https://github.com/caraya05/barrido) | Desinstala apps del todo, con los archivos que dejan escondidos. |
| <img src="https://raw.githubusercontent.com/caraya05/transforma/main/docs/icono.png" width="40" alt=""> | [**Transforma**](https://github.com/caraya05/transforma) | Convierte fotos, vídeos y audio arrastrando y soltando. |
| <img src="https://raw.githubusercontent.com/caraya05/folio/main/docs/icono.png" width="40" alt=""> | [**Folio**](https://github.com/caraya05/folio) | Une, ordena, firma y comprime PDFs. |
| <img src="https://raw.githubusercontent.com/caraya05/burbuja/main/docs/icono.png" width="40" alt=""> | [**Burbuja**](https://github.com/caraya05/burbuja) | Graba tu pantalla con tu cámara en una burbuja. |
| <img src="https://raw.githubusercontent.com/caraya05/pulso/main/docs/icono.png" width="40" alt=""> | [**Pulso**](https://github.com/caraya05/pulso) | CPU, memoria y red en la barra de menús, y qué app frena tu Mac. |

## Desarrollador

<table>
  <tr>
    <td><img src="docs/desarrollador.png" width="72" alt="caraya05"></td>
    <td>
      <b>Creado por <a href="https://github.com/caraya05">caraya05</a></b><br>
      Apps nativas para Mac, gratuitas, de código abierto y sin rastreo.
    </td>
  </tr>
</table>

## Licencia

[MIT](LICENSE): úsala, modifícala y compártela libremente.

---

<details>
<summary><b>English</b></summary>

**Faro** shows your reminders **full-screen**, in large type, with a repeating sound and spoken aloud, until you dismiss or snooze them — made for people who miss macOS's small notifications. Type reminders the way you'd say them in Spanish («mañana a las 9 llamar al banco», «cada 2 horas levántate») — from the app or from anywhere with ⌥⇧⌘A — and set interval reminders that only fire within a time window. It can also pick specific reminders (or whole lists) from Apple Reminders and show only those in big. No network, no accounts, no tracking. macOS 26+, universal (Apple silicon & Intel). [Download](https://github.com/caraya05/faro/releases/latest/download/Faro.zip). First launch: System Settings › Privacy & Security › *Open Anyway*. Build with `./compilar.sh` (Command Line Tools only). MIT license.

</details>
