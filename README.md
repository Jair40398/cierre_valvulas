# Cierre de válvulas

App para Android que usa el equipo de campo de Petramas para registrar el cierre de válvulas: toma las fotos, les pone la hora con segundos, calcula la duración y arma el reporte del día para enviarlo por WhatsApp.

## Instalar en el celular

1. Entra a **[Descargar la última versión](https://github.com/Jair40398/cierre_valvulas/releases/latest)** y toca el archivo `.apk`.
2. Si el celular pregunta, permite **instalar apps de fuentes desconocidas** para el navegador o el administrador de archivos.
3. Toca **Instalar** y espera a que termine.
4. Abre **Cierre de válvulas** y acepta el permiso de **cámara**.

> ⚠️ Si ya tienes una versión anterior y te pide desinstalarla, **primero envía o copia tus fotos y registros**. Al desinstalar la app se borran.

## Cómo se usa

1. Elige el punto arriba: **Cárcamo**, N01, K01, K02, T01, PM01 o M01.
2. Toca **Registrar inicio** y toma la foto con la fuga.
3. Cuando la válvula esté cerrada, toca **Registrar cierre** y toma la foto.
4. Repite con los demás puntos.
5. Al terminar, usa **Copiar reporte** o **Compartir**.

### Cárcamo

- Toca **Registrar inicio** y toma la **primera foto**.
- Si el cárcamo **tiene líquido**, cuando termines toma la **segunda foto** con **Registrar cierre**. La app calcula la duración, igual que en los demás puntos.
- Si el cárcamo está **vacío**, no tomes segunda foto: toca **Cárcamo vacío (sin segunda foto)**. Queda como *Vacío* y aparece en el reporte.

### Si te equivocas

En la lista **Registros**, desliza una tarjeta hacia la izquierda para borrarla o archivarla.

## Reporte

- **MAÑANA**: cierres que empezaron antes de las 12:00.
- **TARDE**: cierres que empezaron desde las 12:00.
- **Cárcamo vacío**: sección aparte con la hora de cada foto.
- Si a un punto le falta la foto de inicio o de cierre, aparece un aviso debajo de las tablas.

Ejemplo:

```text
*TARDE*
Punto | Inicio → Final | Dur.
K01 | 14:10 → 14:12 | 2' 05"
T01 | 14:15 → 14:16 | 1' 40"

*Cárcamo vacío*
09:30
```

## Compartir por WhatsApp

El botón **Compartir** envía en pasos:

1. Por cada punto, sus fotos en orden.
2. Al final, el reporte general del día.

Android no deja mandar varios mensajes con un solo toque, así que en cada paso eliges el grupo y vuelves a la app para seguir.

## Para quien mantiene el código

El repositorio guarda solo el código. El APK se genera en GitHub Actions:

1. Sube cambios a la rama `main`, o ve a **Actions → APK → Run workflow**.
2. Cuando termine, descarga el artefacto **cierre-valvulas-apk** desde la ejecución.
3. Para publicar una versión nueva, crea un **Release** con el APK en **Releases → Draft a new release**. El enlace de arriba siempre apunta al último release.

Estructura:

```text
.github/workflows/apk.yml             # Compila el APK
cierre_valvulas/cierre_valvulas/
├── lib/main.dart                     # Toda la app
└── pubspec.yaml                      # Versión y dependencias
```

Los puntos están en `lib/main.dart`, en la constante `puntos`. El orden es el que se muestra en la app:

```dart
const puntos = ['CAR', 'N01', 'K01', 'K02', 'T01', 'PM01', 'M01']; // CAR = Cárcamo
```

Para compilar en tu PC hace falta Flutter; `flutter create --platforms=android .` genera la carpeta `android/` sin tocar `lib/`. Revisa con `git status` antes de hacer commit.
