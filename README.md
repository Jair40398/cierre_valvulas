# Cierre de válvulas

App Android (Flutter) para registrar el cierre de válvulas en campo, Petramas. Toma las fotos de **inicio** (con fuga) y **cierre** de cada punto, les pone la hora con segundos, arma el reporte del día y lo envía por WhatsApp.

## Descargar la app

Descarga el APK para Android desde MediaFire:

[Descargar cierre-de-valvula.apk](https://www.mediafire.com/file/ih58zhwjb1jsosf/cierre-de-valvula.apk/file)

## Qué hace

- Registra fotos por punto de inspección: **N01, T01, PM01, M01, K01 y K02**.
- Cada foto sale con la fecha y la hora (con segundos) estampadas en la esquina.
- Guarda las fotos en el celular (carpeta `CierreValvulas/AAAA-MM-DD`) y en la galería, en el álbum *CierreValvulas*.
- Calcula la duración de cada cierre (hora final − hora inicio).
- Arma el **reporte del día** en tablas MAÑANA y TARDE, ordenadas por hora de inicio.
- Avisa si a un punto le falta la foto de antes o de después.
- En *Registros*, cada punto tiene su propio botón para **compartir solo sus fotos**, sin pasar por los demás.
- Funciona sin internet. Todo se guarda en el teléfono.

## Cómo se usa

1. Elige el punto (N01, T01, PM01, M01, K01 o K02).
2. Toca **Registrar inicio** y toma la foto con la fuga.
3. Cuando la válvula esté cerrada, toca **Registrar cierre** y toma la foto.
4. Repite con los demás puntos.
5. Al terminar, usa **Copiar reporte** o **Compartir**.

Si te equivocas, puedes borrar un registro deslizándolo hacia la izquierda en la lista *Registros* (cada tarjeta es un punto con sus fotos).

## Reporte

- **MAÑANA**: pares cuyo inicio es antes de las 12:00.
- **TARDE**: pares cuyo inicio es desde las 12:00.
- Si no hay registros en una franja, esa tabla no aparece.
- El tiempo final se calcula con la hora y minuto del inicio más la duración, sin segundos.

Ejemplo:

```text
TARDE
Punto | Inicio → Final | Dur.
N01 | 19:10 → 19:10 | 0' 03"
T01 | 19:11 → 19:11 | 0' 03"
PM01 | 19:11 → 19:11 | 0' 58"
M01 | 19:11 → 19:11 | 0' 05"
```

Los avisos van debajo de las tablas, por ejemplo: `- Falta el antes o después de N01`.

## Compartir por WhatsApp

El botón **Compartir** envía en pasos, igual que se hace a mano:

1. Por cada punto: las **2 fotos** (inicio y cierre) con el mensaje `Desaguado N01` (nombre del punto correspondiente).
2. Al final: el **reporte general del día**.

En cada paso la app muestra un aviso ("Envío 2 de 5"). Al tocar **Enviar** se abre WhatsApp, eliges el grupo y vuelves a la app para el siguiente paso. Android no permite mandar varios mensajes seguidos con un solo toque, por eso hay que elegir el grupo en cada envío.

## Generar el APK

También puedes generar el APK desde GitHub Actions:

1. Haz push a la rama `main` (o ve a **Actions → APK → Run workflow**).
2. Cuando termine, entra a la ejecución y descarga el artefacto **cierre-valvulas-apk**.
3. Pásalo al celular e instálalo (puede pedir permitir la instalación de orígenes desconocidos).

El workflow usa Flutter estable y Java 21. Genera la carpeta `android/` en cada compilación, así que el repo solo guarda el código, y también aplica:

- El permiso de cámara.
- `minSdk` 26.
- El ícono de la app.
- El nombre "Cierre de válvulas".

## Compilar en tu PC

Requiere Flutter instalado.

```bash
cd cierre_valvulas/cierre_valvulas
flutter create --platforms=android --org pe.petramas --project-name cierre_valvulas .
flutter pub get
flutter run
```

> `flutter create` no pisa `lib/` ni `pubspec.yaml` si ya existen, pero revisa con `git status` antes de hacer commit. En `AndroidManifest.xml` agrega el permiso de cámara y sube `minSdk` a 26, como hace el workflow.

## Estructura

```text
.github/workflows/apk.yml            # Compila el APK en GitHub Actions
cierre_valvulas/cierre_valvulas/
├── lib/main.dart                    # Toda la app (UI, cámara, reporte, compartir)
├── pubspec.yaml                     # Dependencias
└── icons/mipmap-*/ic_launcher.png   # Ícono de la app (válvula mariposa)
```

## Dependencias

| Paquete | Para qué |
| --- | --- |
| `camera` | Tomar las fotos |
| `image` | Estampar fecha y hora en la foto |
| `gal` | Guardar en la galería |
| `path_provider` | Carpeta de fotos de la app |
| `shared_preferences` | Guardar los registros del día |
| `share_plus` | Compartir a WhatsApp |

## Paleta

| Rol | Color |
| --- | --- |
| Azul cobalto principal | `#0056B3` |
| Negro carbón / actuador | `#1C1C1C` |
| Gris plata / disco | `#CCCCCC` |
| Blanco puro / acentos | `#FFFFFF` |
| Azul celeste / brillo | `#2086E5` |

## Cambiar los puntos

Los puntos están en la constante `puntos` al inicio de `lib/main.dart`:

```dart
const puntos = ['N01', 'T01', 'PM01', 'M01', 'K01', 'K02'];
```

Agrega o quita códigos según las válvulas en funcionamiento.
