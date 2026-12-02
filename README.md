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

---

## ¿Para quién es?

Para quien **no ve bien o se le pasan** las notificaciones pequeñas de macOS: tomar una medicina, una cita, una llamada importante… Faro no muestra un globito en una esquina: **ocupa toda la pantalla** y no se va hasta que pulsas «Listo» o lo pospones.

## Qué hace

- **Alerta a pantalla completa** con fondo de cristal, título enorme, sonido que se repite y lectura en voz alta.
- **Listo** con un clic (o la tecla Intro) o **posponer** 5, 10 o 30 minutos.
- **Repeticiones**: una vez, todos los días, de lunes a viernes, cada semana o cada mes.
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

1. Pulsa **+** (o ⌘N), escribe qué tienes que recordar, elige día y hora y pulsa **Añadir**.
2. Pulsa la campana de la barra de herramientas (**Probar alerta**) para ver cómo se verá.
3. Para usar tus recordatorios de Apple: en la barra lateral, **Conectar con Recordatorios** → entra en una lista → pulsa la **campana** de los que quieras en grande, o activa **«Avisar en grande de toda la lista»**.

> Los recordatorios de Apple que llevan más de 12 horas atrasados no saltan (para no llenarte de avisos viejos); solo se muestran en rojo.

## Permisos y privacidad

- **Recordatorios** (opcional): solo si conectas tus listas de Apple. Faro no borra nada de tu cuenta; solo marca como hechos los que tú confirmas.
- **Nada sale de tu Mac**: sin internet, sin cuentas, sin estadísticas ni publicidad. Tus avisos se guardan en `~/Library/Application Support/Faro`.

## Compilar desde el código

Solo necesitas las herramientas de línea de comandos de Xcode (no hace falta Xcode completo):

```bash
xcode-select --install
git clone https://github.com/caraya05/faro.git
cd faro
./compilar.sh
open build/Faro.app
```

`./compilar.sh --zip` crea además el `.zip` listo para publicar.

## Más apps de la misma familia

| | |
|---|---|
| [**Barrido**](https://github.com/caraya05/barrido) | Desinstala apps del todo, con los archivos que dejan escondidos. |
| [**Transforma**](https://github.com/caraya05/transforma) | Convierte fotos, vídeos y audio arrastrando y soltando. |
| [**Folio**](https://github.com/caraya05/folio) | Une, ordena, firma y comprime PDFs. |
| [**Burbuja**](https://github.com/caraya05/burbuja) | Graba tu pantalla con tu cámara en una burbuja. |

## Licencia

[MIT](LICENSE): úsala, modifícala y compártela libremente.

---

<details>
<summary><b>English</b></summary>

**Faro** shows your reminders **full-screen**, in large type, with a repeating sound and spoken aloud, until you dismiss or snooze them — made for people who miss macOS's small notifications. It can also pick specific reminders (or whole lists) from Apple Reminders and show only those in big. No network, no accounts, no tracking. macOS 26+, universal (Apple silicon & Intel). [Download](https://github.com/caraya05/faro/releases/latest/download/Faro.zip). First launch: System Settings › Privacy & Security › *Open Anyway*. Build with `./compilar.sh` (Command Line Tools only). MIT license.

</details>
