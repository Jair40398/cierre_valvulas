import 'dart:convert';
import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Paleta valve-color-palette v2
// Marca (azul): barra, botones, selección. El ESTADO se lee por color propio (gris / ámbar / verde).
const azulCobalto = Color(0xFF0056B3); // marca: acción principal y selección
const negroCarbon = Color(0xFF1C1C1C); // texto
const grisPlata = Color(0xFFB8C2CE); // bordes suaves de tarjetas y divisores
const grisBorde = Color(0xFF8A97A8); // bordes de controles (contraste 3:1, visible al sol)
const blancoPuro = Color(0xFFFFFFFF); // superficies
const azulCeleste = Color(0xFF2086E5); // acento decorativo (progreso)
// Estados de la válvula
const ambar = Color(0xFFB45309); // pendiente: hay fuga abierta, falta el cierre
const ambarSuave = Color(0xFFFFF1D0);
const verde = Color(0xFF1B7F3B); // cerrada: listo
const verdeSuave = Color(0xFFDDF3E4);
const rojoError = Color(0xFFC62828); // foto huérfana (cierre sin inicio)
// Tonos oscuros solo para TEXTO de estado (contraste AA sobre blanco y fondos suaves)
const ambarTexto = Color(0xFF92400E);
const verdeTexto = Color(0xFF146B32);
// Tonos derivados de la paleta (misma familia, solo más claros)
const cobaltoSuave = Color(0xFFD6E7FA);
const celesteSuave = Color(0xFFE6F1FC);
const fondoApp = Color(0xFFF3F6FA);
const textoSuave = Color(0xFF4A4F55);

const puntos = ['CAR', 'N01', 'K01', 'K02', 'T01', 'PM01', 'M01']; // CAR = Cárcamo
String nombrePunto(String p) => p == 'CAR' ? 'Cárcamo' : p;
const meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
List<CameraDescription> cams = [];

String two(int n) => n.toString().padLeft(2, '0');
String hm(DateTime d) => '${two(d.hour)}:${two(d.minute)}';
String dur(int s) => "${s ~/ 60}' ${two(s % 60)}\"";

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    cams = await availableCameras();
  } catch (_) {}
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      fontFamily: 'AtkinsonHyperlegible',
      colorScheme: ColorScheme.fromSeed(seedColor: azulCobalto).copyWith(
        primary: azulCobalto,
        onPrimary: blancoPuro,
        primaryContainer: cobaltoSuave,
        onPrimaryContainer: azulCobalto,
        secondary: azulCeleste,
        onSecondary: blancoPuro,
        secondaryContainer: cobaltoSuave,
        onSecondaryContainer: azulCobalto,
        tertiary: azulCeleste,
        surface: blancoPuro,
        surfaceTint: Colors.transparent,
        onSurface: negroCarbon,
        onSurfaceVariant: textoSuave,
        surfaceContainerLow: fondoApp,
        surfaceContainer: blancoPuro,
        outline: grisPlata,
        outlineVariant: grisPlata,
      ),
      scaffoldBackgroundColor: fondoApp,
      appBarTheme: const AppBarTheme(
        backgroundColor: blancoPuro,
        foregroundColor: negroCarbon,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: azulCobalto, width: 3)),
        titleTextStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: negroCarbon,
        ),
      ),
      cardTheme: CardThemeData(
        color: blancoPuro,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: grisPlata),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: azulCobalto,
          foregroundColor: blancoPuro,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: azulCobalto,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: azulCobalto),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: blancoPuro,
        indicatorColor: cobaltoSuave,
        iconTheme: WidgetStateProperty.resolveWith((st) => IconThemeData(
              color: st.contains(WidgetState.selected) ? azulCobalto : textoSuave,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
              fontSize: 12,
              fontWeight: st.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
              color: st.contains(WidgetState.selected) ? azulCobalto : textoSuave,
            )),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: azulCobalto,
        foregroundColor: blancoPuro,
      ),
    ),
    home: const Home(),
  ));
}

class Rec {
  final String punto, path;
  final bool inicio;
  final DateTime t;
  bool arch; // archivado: sale del reporte y del día, pero no se pierde
  final bool vacio; // cárcamo vacío: una sola foto de evidencia
  Rec(this.punto, this.inicio, this.t, this.path, [this.arch = false, this.vacio = false]);
  Map<String, dynamic> toJson() =>
      {'p': punto, 'i': inicio, 't': t.toIso8601String(), 'f': path, 'a': arch, 'v': vacio};
  factory Rec.fromJson(Map<String, dynamic> j) => Rec(j['p'], j['i'], DateTime.parse(j['t']),
      j['f'], j['a'] == true, j['v'] == true);
}

// Pega la hora (con segundos) en la esquina, como la foto original.
String sellar(Map<String, String> a) {
  var im = img.decodeJpg(File(a['src']!).readAsBytesSync())!;
  im = img.bakeOrientation(im);
  // Tamaño final fijo: 1440x1920 (foto vertical). Si salió horizontal: 1920x1440.
  final vertical = im.height >= im.width;
  final tw = vertical ? 1440 : 1920;
  final th = vertical ? 1920 : 1440;
  // Recorte centrado a proporción 3:4 (lo mismo que marca el recuadro de la cámara).
  final objetivo = tw / th;
  final actual = im.width / im.height;
  if ((actual - objetivo).abs() > 0.002) {
    var cw = im.width;
    var ch = im.height;
    if (actual > objetivo) {
      cw = (im.height * objetivo).round();
    } else {
      ch = (im.width / objetivo).round();
    }
    im = img.copyCrop(im, x: (im.width - cw) ~/ 2, y: (im.height - ch) ~/ 2, width: cw, height: ch);
  }
  im = img.copyResize(
    im,
    width: tw,
    height: th,
    interpolation: im.width > tw ? img.Interpolation.average : img.Interpolation.cubic,
  );
  final w = im.width, h = im.height;
  img.fillRect(im, x1: w - 560, y1: h - 72, x2: w, y2: h, color: img.ColorRgb8(255, 255, 255));
  img.drawString(im, a['txt']!, font: img.arial48, x: w - 545, y: h - 62, color: img.ColorRgb8(0, 0, 0));
  File(a['dst']!).writeAsBytesSync(img.encodeJpg(im, quality: 90));
  return a['dst']!;
}

// Reglas del reporte: pares inicio/final, MAÑANA/TARDE, orden cronologico, avisos.
String reporte(List<Rec> recs) {
  final avisos = <String>{};
  final pares = <List<Rec>>[];
  for (final p in puntos) {
    final r = recs.where((x) => x.punto == p).toList()..sort((a, b) => a.t.compareTo(b.t));
    Rec? ini;
    for (final x in r) {
      if (x.vacio) continue;
      if (x.inicio) {
        if (ini != null) avisos.add('Falta el antes o después de $p');
        ini = x;
      } else if (ini == null) {
        avisos.add('Falta el antes o después de $p');
      } else {
        pares.add([ini, x]);
        ini = null;
      }
    }
    if (ini != null) avisos.add('Falta el antes o después de $p');
  }
  pares.sort((a, b) => a[0].t.compareTo(b[0].t));
  String tabla(String titulo, List<List<Rec>> ps) {
    final l = ['*$titulo*', 'Punto | Inicio → Final | Dur.'];
    for (final p in ps) {
      final s = p[1].t.difference(p[0].t).inSeconds;
      final t0 = p[0].t;
      final base = DateTime(t0.year, t0.month, t0.day, t0.hour, t0.minute);
      l.add('${nombrePunto(p[0].punto)} | ${hm(t0)} → ${hm(base.add(Duration(seconds: s)))} | ${dur(s)}');
    }
    return l.join('\n');
  }
  final m = pares.where((p) => p[0].t.hour < 12).toList();
  final t = pares.where((p) => p[0].t.hour >= 12).toList();
  final out = <String>[];
  if (m.isNotEmpty) out.add(tabla('MAÑANA', m));
  if (t.isNotEmpty) out.add(tabla('TARDE', t));
  final vacios = recs.where((x) => x.vacio && !x.arch).toList()..sort((a, b) => a.t.compareTo(b.t));
  if (vacios.isNotEmpty) {
    out.add(['*Cárcamo vacío*', ...vacios.map((v) => '${hm(v.t)}')].join('\n'));
  }
  var s = out.join('\n\n');
  if (avisos.isNotEmpty) s += '${s.isEmpty ? '' : '\n\n'}${avisos.map((a) => '- $a').join('\n')}';
  return s;
}

// Grupos para enviar: por cada punto, sus 2 fotos (inicio, final) en orden cronologico.
// Si una foto queda sin par, se envia sola igual.
// Fundido que mantiene el contenido arriba y a todo el ancho (sin saltos al cambiar de tamaño).
Widget _apilar(Widget? actual, List<Widget> previos) => Stack(
      fit: StackFit.passthrough,
      alignment: Alignment.topCenter,
      children: [...previos, if (actual != null) actual],
    );

// Aro que late suave detrás del ícono mientras el cierre está pendiente.
class _Pulso extends StatefulWidget {
  final Color color;
  final bool activo;
  final Widget child;
  const _Pulso({required this.color, required this.activo, required this.child});
  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    _sincronizar();
  }

  @override
  void didUpdateWidget(_Pulso old) {
    super.didUpdateWidget(old);
    _sincronizar();
  }

  void _sincronizar() {
    if (widget.activo) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
      width: 44,
      height: 44,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          // El aro se expande en el 65% del ciclo y descansa el resto (latido, no parpadeo).
          final raw = _c.value / 0.65;
          final t = raw > 1 ? 1.0 : raw;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (widget.activo)
                Positioned(
                  left: -9 * t,
                  top: -9 * t,
                  width: 44 + 18 * t,
                  height: 44 + 18 * t,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: widget.color.withValues(alpha: 0.35 * (1 - t)),
                    ),
                  ),
                ),
              Positioned.fill(child: child!),
            ],
          );
        },
        child: widget.child,
      ),
      ),
    );
  }
}

class Grupo {
  final String punto;
  final List<Rec> fotos;
  Grupo(this.punto, this.fotos);
}

class EnvioItem {
  final String titulo;
  final String detalle;
  final IconData icono;

  const EnvioItem(this.titulo, this.detalle, this.icono);

  factory EnvioItem.fotos(String punto, int n) => EnvioItem(
        'Fotos de $punto',
        '$n ${n == 1 ? 'foto' : 'fotos'}',
        Icons.photo_library_outlined,
      );

  factory EnvioItem.reporte() => const EnvioItem(
        'Reporte del día',
        'Resumen MAÑANA / TARDE',
        Icons.description_outlined,
      );
}

Future<bool> confirmarEnvio(BuildContext context, EnvioItem item) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: Icon(item.icono),
      title: Text(item.titulo),
      content: Text(
        '${item.detalle}\n\n'
        'Elige el grupo de WhatsApp. Al terminar, vuelve a la app.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.send),
          label: const Text('Enviar'),
        ),
      ],
    ),
  );
  return ok ?? false;
}

List<Grupo> grupos(List<Rec> recs) {
  final gs = <Grupo>[];
  for (final p in puntos) {
    final r = recs.where((x) => x.punto == p).toList()..sort((a, b) => a.t.compareTo(b.t));
    Rec? ini;
    for (final x in r) {
      if (x.inicio) {
        if (ini != null) gs.add(Grupo(p, [ini]));
        ini = x;
      } else if (ini == null) {
        gs.add(Grupo(p, [x]));
      } else {
        gs.add(Grupo(p, [ini, x]));
        ini = null;
      }
    }
    if (ini != null) gs.add(Grupo(p, [ini]));
  }
  gs.sort((a, b) => a.fotos.first.t.compareTo(b.fotos.first.t));
  return gs;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String punto = 'CAR';
  List<Rec> recs = [];
  bool busy = false;
  int pagina = 0;
  bool copiado = false;
  int _copiadoId = 0;

  // Duración de animación; en 0 si el teléfono tiene activado "reducir animaciones".
  Duration _dur(int ms) =>
      MediaQuery.of(context).disableAnimations ? Duration.zero : Duration(milliseconds: ms);

  Future<void> _copiar(String rep) async {
    await Clipboard.setData(ClipboardData(text: rep));
    HapticFeedback.lightImpact();
    final id = ++_copiadoId;
    if (!mounted) return;
    setState(() => copiado = true);
    await Future.delayed(const Duration(milliseconds: 1600));
    if (mounted && id == _copiadoId) setState(() => copiado = false);
  }

  @override
  void initState() {
    super.initState();
    cargar();
  }

  List<Rec> get hoy {
    final n = DateTime.now();
    return recs
        .where((r) => !r.arch && r.t.year == n.year && r.t.month == n.month && r.t.day == n.day)
        .toList()
      ..sort((a, b) => a.t.compareTo(b.t));
  }

  List<Rec> get archivadosHoy {
    final n = DateTime.now();
    return recs
        .where((r) => r.arch && r.t.year == n.year && r.t.month == n.month && r.t.day == n.day)
        .toList()
      ..sort((a, b) => a.t.compareTo(b.t));
  }

  Rec? get ultimoDelPunto {
    final registros = hoy.where((r) => r.punto == punto).toList();
    return registros.isEmpty ? null : registros.last;
  }

  Future<void> cargar() async {
    final sp = await SharedPreferences.getInstance();
    final s = sp.getString('recs');
    final cargados = s == null
        ? <Rec>[]
        : (jsonDecode(s) as List).map((e) => Rec.fromJson(e)).toList();
    if (mounted) setState(() => recs = cargados);
  }

  Future<void> guardar() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('recs', jsonEncode(recs.map((r) => r.toJson()).toList()));
  }

  Future<void> tomar(bool inicio, {bool vacio = false}) async {
    final tipo = vacio ? 'VACIO' : (inicio ? 'INICIO' : 'FINAL');
    final r = await Navigator.push<Map>(
        context, MaterialPageRoute(builder: (_) => CamPage(titulo: '$punto · ${vacio ? 'VACÍO' : tipo}')));
    if (r == null) return;
    setState(() => busy = true);
    final t = r['t'] as DateTime;
    final base = await getApplicationDocumentsDirectory();
    final d = '${t.year}-${two(t.month)}-${two(t.day)}';
    final dir = Directory('${base.path}/CierreValvulas/$d')..createSync(recursive: true);
    final hh = '${two(t.hour)}${two(t.minute)}${two(t.second)}';
    final dst = '${dir.path}/${punto}_${tipo}_$hh.jpg';
    final txt = '${t.day} ${meses[t.month - 1]} ${t.year} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
    await compute(sellar, {'src': r['p'] as String, 'dst': dst, 'txt': txt});
    try {
      await Gal.putImage(dst, album: 'CierreValvulas');
    } catch (_) {}
    recs.add(Rec(punto, inicio, t, dst, false, vacio));
    await guardar();
    if (mounted) {
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(vacio ? 'Cárcamo vacío guardado' : 'Foto de ${inicio ? 'inicio' : 'cierre'} guardada')),
      );
    }
  }

  // Cárcamo: una foto = vacío (se confirma con el botón); dos fotos = tenía líquido.
  void _terminarCarcamoVacio() {
    final u = ultimoDelPunto;
    if (u == null || !u.inicio) return;
    final idx = recs.indexOf(u);
    setState(() => recs[idx] = Rec(u.punto, false, u.t, u.path, u.arch, true));
    guardar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Cárcamo vacío registrado')),
    );
  }

  void _accionPrincipal(bool cierrePendiente) => tomar(!cierrePendiente);

  Future<void> mostrarRegistro(bool cierrePendiente) async {
    final inicio = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              title: Text('Registrar foto'),
              subtitle: Text('Selecciona el paso para $punto.'),
            ),
            ListTile(
              leading: const Icon(Icons.water_drop_outlined),
              title: const Text('Registrar inicio'),
              subtitle: const Text('Fotografía el punto mientras hay fuga.'),
              enabled: !busy && !cierrePendiente,
              onTap: () => Navigator.pop(ctx, true),
            ),
            ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Registrar cierre'),
              subtitle: const Text('Fotografía el punto cuando esté cerrado.'),
              enabled: !busy && cierrePendiente,
              onTap: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    );
    if (inicio != null && mounted) await tomar(inicio);
  }

  void _avisoConDeshacer(String texto, Future<void> Function() deshacer) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(texto),
        action: SnackBarAction(label: 'Deshacer', onPressed: () => deshacer()),
      ),
    );
  }

  // Elimina las fotos del grupo de la lista (un solo aviso y un solo "Deshacer" para todas).
  Future<void> eliminarGrupo(Grupo g) async {
    final quitados = <MapEntry<int, Rec>>[];
    for (final r in g.fotos) {
      final i = recs.indexOf(r);
      if (i >= 0) quitados.add(MapEntry(i, r));
    }
    if (quitados.isEmpty) return;
    quitados.sort((a, b) => a.key.compareTo(b.key));
    setState(() {
      for (final q in quitados) {
        recs.remove(q.value);
      }
    });
    await guardar();
    if (!mounted) return;
    _avisoConDeshacer('${g.punto} eliminado', () async {
      setState(() {
        for (final q in quitados) {
          recs.insert(q.key > recs.length ? recs.length : q.key, q.value);
        }
      });
      await guardar();
    });
  }

  // Archivar saca el grupo del día y del reporte sin borrarlo; restaurar lo devuelve.
  Future<void> archivarGrupo(Grupo g, bool archivar) async {
    setState(() {
      for (final r in g.fotos) {
        r.arch = archivar;
      }
    });
    await guardar();
    if (!mounted) return;
    _avisoConDeshacer(archivar ? '${g.punto} archivado' : '${g.punto} restaurado', () async {
      setState(() {
        for (final r in g.fotos) {
          r.arch = !archivar;
        }
      });
      await guardar();
    });
  }

  // Envia solo las fotos del punto de la pestaña activa y al final el reporte del dia.
  Future<void> compartirPorPuntos(List<Rec> lista, String rep) async {
    final actual = punto; // fija la pestaña al tocar el botón
    final gs = grupos(lista).where((g) => g.punto == actual).toList();
    for (final g in gs) {
      final item = EnvioItem.fotos(nombrePunto(g.punto), g.fotos.length);
      if (!await confirmarEnvio(context, item) || !mounted) return;
      await Share.shareXFiles(g.fotos.map((r) => XFile(r.path)).toList(), text: 'Desaguado ${g.punto}');
      if (!mounted) return;
    }
    final item = EnvioItem.reporte();
    if (await confirmarEnvio(context, item)) await Share.share(rep);
  }

  // Comparte solo un punto (sus 1 o 2 fotos), sin pasar por los demas.
  Future<void> compartirGrupo(Grupo g) async {
    final item = EnvioItem.fotos(nombrePunto(g.punto), g.fotos.length);
    if (!await confirmarEnvio(context, item) || !mounted) return;
    await Share.shareXFiles(g.fotos.map((r) => XFile(r.path)).toList(), text: 'Desaguado ${g.punto}');
  }

  @override
  Widget build(BuildContext context) {
    final lista = hoy;
    final rep = reporte(lista);
    final ultimo = ultimoDelPunto;
    final cierrePendiente = ultimo?.inicio == true;
    final horaUltimo = ultimo == null
        ? 'hora no disponible'
        : '${hm(ultimo.t)}:${two(ultimo.t.second)}';
    final scheme = Theme.of(context).colorScheme;
    final estado = cierrePendiente
        ? 'Cierre pendiente'
        : ultimo == null
            ? 'Sin iniciar'
            : ultimo.vacio
                ? 'Vacío'
                : 'Cerrada';
    final detalleEstado = cierrePendiente
        ? (punto == 'CAR'
            ? 'Primera foto a $horaUltimo. Si tiene líquido, toma la segunda al terminar; si no, toca "Cárcamo vacío".'
            : 'Inicio registrado a $horaUltimo. Toma la foto cuando la válvula quede cerrada.')
        : ultimo == null
            ? 'Registra una foto del punto $punto con fuga para comenzar.'
            : ultimo.vacio
                ? 'Cárcamo vacío registrado a $horaUltimo. Puedes iniciar otra revisión.'
                : 'Último cierre a $horaUltimo. Puedes iniciar otra revisión.';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cierre de válvulas'),
      ),
      body: SafeArea(
        top: false,
        child: AnimatedSwitcher(
          duration: _dur(220),
          layoutBuilder: _apilar,
          child: KeyedSubtree(
            key: ValueKey(pagina),
            child: pagina == 0
                ? _pantallaRegistrar(lista, rep, ultimo, cierrePendiente, estado, detalleEstado)
                : _pantallaRegistros(lista, scheme),
          ),
        ),
      ),
      floatingActionButton: AnimatedSwitcher(
        duration: _dur(200),
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: pagina == 1
            ? FloatingActionButton.extended(
                key: const ValueKey('fab'),
                onPressed: busy ? null : () => mostrarRegistro(cierrePendiente),
                icon: const Icon(Icons.add),
                label: const Text('Registrar foto'),
              )
            : const SizedBox.shrink(key: ValueKey('sinfab')),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: pagina,
        onDestinationSelected: (index) => setState(() => pagina = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.camera_alt_outlined),
            selectedIcon: Icon(Icons.camera_alt),
            label: 'Registrar',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: 'Registros',
          ),
        ],
      ),
    );
  }

  // Fondo que aparece detrás de la fila al deslizar (ícono + palabra, para que se entienda sin adivinar).
  Widget _fondoSwipe(String texto, IconData icono, Color fondo, Color frente, bool izquierda) {
    final etiqueta = Text(texto, style: TextStyle(color: frente, fontWeight: FontWeight.w700));
    return Container(
      alignment: izquierda ? Alignment.centerLeft : Alignment.centerRight,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(16)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: izquierda
            ? [Icon(icono, color: frente), const SizedBox(width: 8), etiqueta]
            : [etiqueta, const SizedBox(width: 8), Icon(icono, color: frente)],
      ),
    );
  }

  // Fila de un punto. Derecha: archivar (o restaurar). Izquierda: eliminar.
  Widget _filaGrupo(Grupo g, ColorScheme scheme, {required bool archivado}) {
    final n = g.fotos.length;
    final completo = n == 2;
    return Dismissible(
      key: ValueKey('${archivado ? 'arc' : 'act'}-${g.fotos.first.path}'),
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.35,
        DismissDirection.endToStart: 0.45,
      },
      onUpdate: (d) {
        if (d.reached && !d.previousReached) HapticFeedback.selectionClick();
      },
      background: _fondoSwipe(
        archivado ? 'Restaurar' : 'Archivar',
        archivado ? Icons.unarchive_outlined : Icons.archive_outlined,
        cobaltoSuave,
        azulCobalto,
        true,
      ),
      secondaryBackground:
          _fondoSwipe('Eliminar', Icons.delete_outline, scheme.errorContainer, scheme.onErrorContainer, false),
      onDismissed: (dir) {
        if (dir == DismissDirection.startToEnd) {
          archivarGrupo(g, !archivado);
        } else {
          eliminarGrupo(g);
        }
      },
      child: Card(
        margin: const EdgeInsets.only(bottom: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        color: archivado ? fondoApp : (g.punto == punto ? celesteSuave : blancoPuro),
        child: ListTile(
          leading: Icon(
            completo ? Icons.check_circle_outline : (g.fotos.first.inicio ? Icons.pending_actions : Icons.error_outline),
            color: archivado ? textoSuave : (completo ? verde : (g.fotos.first.inicio ? ambar : rojoError)),
          ),
          title: Text(
            '${g.punto} · $n ${n == 1 ? 'foto' : 'fotos'}',
            style: archivado ? const TextStyle(color: textoSuave) : null,
          ),
          subtitle: Text(
            g.fotos.map((r) => '${r.vacio ? 'Vacío' : (r.inicio ? 'Inicio' : 'Cierre')} ${hm(r.t)}:${two(r.t.second)}').join(' · '),
          ),
          trailing: archivado
              ? IconButton(
                  tooltip: 'Restaurar ${g.punto}',
                  icon: const Icon(Icons.unarchive_outlined),
                  onPressed: () => archivarGrupo(g, false),
                )
              : IconButton(
                  tooltip: 'Compartir ${g.punto}',
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () => compartirGrupo(g),
                ),
        ),
      ),
    );
  }

  Widget _pantallaRegistros(List<Rec> lista, ColorScheme scheme) {
    final tema = Theme.of(context).textTheme;
    final arch = archivadosHoy;
    return RefreshIndicator(
      onRefresh: cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            children: [
              Expanded(child: Text('Registros de hoy', style: tema.titleMedium)),
              Text('${lista.length}', style: tema.labelLarge),
            ],
          ),
          if (lista.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                'Desliza → para archivar, ← para eliminar.',
                style: tema.bodySmall?.copyWith(color: textoSuave),
              ),
            ),
          const SizedBox(height: 8),
          if (lista.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              color: scheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  arch.isEmpty
                      ? 'Todavía no hay fotos. Desliza hacia abajo para actualizar.'
                      : 'No hay registros activos. Los archivados están abajo.',
                ),
              ),
            )
          else
            for (final g in grupos(lista).reversed) _filaGrupo(g, scheme, archivado: false),
          if (arch.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                tilePadding: const EdgeInsets.symmetric(horizontal: 2),
                childrenPadding: EdgeInsets.zero,
                leading: const Icon(Icons.archive_outlined, color: textoSuave),
                title: Text(
                  'Archivados (${arch.length})',
                  style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: textoSuave),
                ),
                children: [
                  for (final g in grupos(arch).reversed) _filaGrupo(g, scheme, archivado: true),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // Estado de un punto hoy: 0 = sin iniciar, 1 = cierre pendiente, 2 = cerrada.
  int _estadoPunto(String p) {
    final r = hoy.where((x) => x.punto == p).toList();
    if (r.isEmpty) return 0;
    if (r.last.vacio) return 3;
    return r.last.inicio ? 1 : 2;
  }

  // Sistema de espacios: 16 de margen, 12 entre bloques, radio 16 en todas las tarjetas.
  static const double _gap = 12;

  String _etiquetaEstado(int e) => switch (e) { 1 => 'Pendiente', 2 => 'Cerrada', 3 => 'Vacío', _ => 'Sin iniciar' };
  Color _colorEstado(int e) => switch (e) { 1 => ambar, 2 => verde, 3 => azulCeleste, _ => textoSuave };
  // Mismo significado que _colorEstado, pero con tonos que cumplen contraste para texto.
  Color _colorTextoEstado(int e) => switch (e) { 1 => ambarTexto, 2 => verdeTexto, 3 => azulCobalto, _ => textoSuave };
  Color _fondoEstado(int e) => switch (e) { 1 => ambarSuave, 2 => verdeSuave, 3 => celesteSuave, _ => fondoApp };

  // 1) Elegir punto: casillas iguales (3 por fila) con el estado de cada válvula.
  Widget _selectorPuntos() {
    const porFila = 4;
    return Column(
      children: [
        for (var f = 0; f < puntos.length; f += porFila) ...[
          if (f > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var i = f; i < f + porFila; i++) ...[
                if (i > f) const SizedBox(width: 8),
                Expanded(child: i < puntos.length ? _casillaPunto(puntos[i]) : const SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _casillaPunto(String p) {
    final sel = punto == p;
    final e = _estadoPunto(p);
    final color = _colorEstado(e);
    return AnimatedContainer(
      duration: _dur(180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: sel ? cobaltoSuave : blancoPuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: sel ? azulCobalto : grisBorde, width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => punto = p);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                Text(
                  nombrePunto(p),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: sel ? azulCobalto : negroCarbon,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: _dur(180),
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 5),
                      AnimatedDefaultTextStyle(
                        duration: _dur(180),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _colorTextoEstado(e)),
                        child: Text(_etiquetaEstado(e)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 2) Tarjeta del punto elegido: estado + qué hacer + el botón de acción, todo junto.
  Widget _tarjetaPunto(Rec? ultimo, bool cierrePendiente, String estado, String detalle) {
    final tema = Theme.of(context).textTheme;
    final e = cierrePendiente ? 1 : (ultimo == null ? 0 : (ultimo.vacio ? 3 : 2));
    final acento = _colorEstado(e);
    final icono = switch (e) {
      1 => Icons.pending_actions,
      2 => Icons.check_circle_outline,
      3 => Icons.remove_circle_outline,
      _ => Icons.camera_alt_outlined,
    };
    final reducir = MediaQuery.of(context).disableAnimations;
    return AnimatedContainer(
      duration: _dur(250),
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: e == 0 ? blancoPuro : _fondoEstado(e),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: e == 0 ? grisPlata : acento, width: 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Pulso(
                color: acento,
                activo: e == 1 && !reducir,
                child: AnimatedContainer(
                  duration: _dur(250),
                  decoration: BoxDecoration(color: _fondoEstado(e), shape: BoxShape.circle),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(e),
                    tween: Tween<double>(begin: 0.7, end: 1.0),
                    duration: _dur(420),
                    curve: Curves.easeOutBack,
                    builder: (context, v, child) => Transform.scale(scale: v, child: child),
                    child: Icon(icono, color: acento),
                  ),
                ),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(nombrePunto(punto), style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.1)),
                    Text(estado,
                        style: tema.labelLarge?.copyWith(color: _colorTextoEstado(e), fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(detalle, style: tema.bodyMedium?.copyWith(color: textoSuave)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : () => _accionPrincipal(cierrePendiente),
            icon: Icon(cierrePendiente ? Icons.check_circle_outline : Icons.water_drop_outlined),
            label: Text(
              cierrePendiente ? 'Registrar cierre' : 'Registrar inicio',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          if (cierrePendiente && punto == 'CAR') ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: busy ? null : _terminarCarcamoVacio,
              icon: const Icon(Icons.remove_circle_outline),
              label: const Text('Cárcamo vacío (sin segunda foto)'),
            ),
          ],
          AnimatedSize(
            duration: _dur(200),
            alignment: Alignment.topCenter,
            child: busy
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 10),
                      const LinearProgressIndicator(color: azulCeleste, backgroundColor: celesteSuave),
                      const SizedBox(height: 4),
                      Text('Guardando foto…', style: tema.bodySmall?.copyWith(color: textoSuave)),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _tituloSeccion(String t) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 8),
        child: Text(t,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      );

  Widget _pantallaRegistrar(List<Rec> lista, String rep, Rec? ultimo, bool cierrePendiente,
      String estado, String detalleEstado) {
    final arriba = <Widget>[
      _tituloSeccion('¿Qué válvula vas a revisar?'),
      _selectorPuntos(),
      const SizedBox(height: _gap),
      AnimatedSwitcher(
        duration: _dur(240),
        layoutBuilder: _apilar,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: SlideTransition(
            position: anim.drive(Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero)),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey(punto),
          child: _tarjetaPunto(ultimo, cierrePendiente, estado, detalleEstado),
        ),
      ),
      const SizedBox(height: 20),
      _tituloSeccion('Reporte de hoy'),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Pantalla alta: el reporte se estira hasta abajo. Pantalla baja: se hace scroll.
        if (box.maxHeight < 660) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              ...arriba,
              SizedBox(height: 150, child: _cajaReporte(context, rep)),
              const SizedBox(height: _gap),
              _accionesReporte(lista, rep),
            ],
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...arriba,
              Expanded(child: _cajaReporte(context, rep)),
              const SizedBox(height: _gap),
              _accionesReporte(lista, rep),
            ],
          ),
        );
      },
    );
  }

  // Vista previa del reporte con jerarquía visual (lo copiado/enviado sigue siendo el texto plano).
  Widget _vistaReporte(BuildContext context, String rep) {
    final base = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: negroCarbon,
          height: 1.5,
          fontFeatures: const [FontFeature.tabularFigures()], // cifras del mismo ancho: las horas se alinean
        );
    if (rep.isEmpty) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.description_outlined, size: 32, color: grisPlata),
          const SizedBox(height: 8),
          Text(
            'El resumen aparecerá aquí después de registrar una foto.',
            textAlign: TextAlign.center,
            style: base?.copyWith(color: textoSuave),
          ),
        ],
      );
    }
    final spans = <InlineSpan>[];
    final lineas = rep.split('\n');
    for (var i = 0; i < lineas.length; i++) {
      final l = lineas[i];
      TextStyle? st = base;
      var txt = l;
      if (l.startsWith('*') && l.endsWith('*') && l.length > 2) {
        txt = l.substring(1, l.length - 1);
        st = base?.copyWith(color: azulCobalto, fontWeight: FontWeight.w800, letterSpacing: 0.4);
      } else if (l.startsWith('Punto |')) {
        st = base?.copyWith(color: textoSuave, fontSize: 12.5, fontWeight: FontWeight.w600);
      } else if (l.startsWith('- ')) {
        st = base?.copyWith(color: ambar, fontWeight: FontWeight.w600);
      }
      spans.add(TextSpan(text: txt + (i < lineas.length - 1 ? '\n' : ''), style: st));
    }
    return SelectableText.rich(TextSpan(children: spans));
  }

  // 3) Reporte: una sola caja con el mismo estilo que las demás tarjetas.
  Widget _cajaReporte(BuildContext context, String rep) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: blancoPuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: grisPlata),
      ),
      child: SingleChildScrollView(
        child: SizedBox(width: double.infinity, child: _vistaReporte(context, rep)),
      ),
    );
  }

  // 4) Enviar: acción principal grande + acción secundaria al lado, en una sola fila.
  Widget _accionesReporte(List<Rec> lista, String rep) {
    return Row(
      children: [
        Expanded(
          flex: 5,
          child: FilledButton.icon(
            onPressed: !lista.any((r) => r.punto == punto) ? null : () => compartirPorPuntos(lista, rep),
            icon: const Icon(Icons.share_outlined),
            label: const FittedBox(child: Text('Enviar por WhatsApp')),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: copiado ? verde : azulCobalto,
              side: BorderSide(color: copiado ? verde : azulCobalto),
            ),
            onPressed: rep.isEmpty ? null : () => _copiar(rep),
            icon: AnimatedSwitcher(
              duration: _dur(180),
              transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
              child: Icon(copiado ? Icons.check : Icons.copy_outlined, key: ValueKey(copiado)),
            ),
            label: FittedBox(child: Text(copiado ? 'Copiado' : 'Copiar')),
          ),
        ),
      ],
    );
  }
}

class CamPage extends StatefulWidget {
  final String titulo;
  const CamPage({super.key, required this.titulo});
  @override
  State<CamPage> createState() => _CamPageState();
}

class _CamPageState extends State<CamPage> {
  CameraController? c;

  @override
  void initState() {
    super.initState();
    if (cams.isNotEmpty) {
      c = CameraController(cams.first, ResolutionPreset.ultraHigh, enableAudio: false);
      c!.initialize().then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    c?.dispose();
    super.dispose();
  }

  Future<void> foto() async {
    final t = DateTime.now();
    final f = await c!.takePicture();
    if (mounted) Navigator.pop(context, {'p': f.path, 't': t});
  }

  @override
  Widget build(BuildContext context) {
    final ok = c != null && c!.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(widget.titulo)),
      body: Center(
        child: ok
            ? CameraPreview(
                c!,
                child: LayoutBuilder(
                  builder: (context, box) =>
                      CustomPaint(size: box.biggest, painter: _MarcoPainter()),
                ),
              )
            : const CircularProgressIndicator(),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: ok
          ? FloatingActionButton.large(onPressed: foto, child: const Icon(Icons.camera_alt))
          : null,
    );
  }
}

// Oscurece lo que quedará fuera de la foto (proporción 3:4) para ver exactamente qué se guarda.
class _MarcoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final ar = size.height >= size.width ? 3 / 4 : 4 / 3;
    var w = size.width;
    var h = size.height;
    if (w / h > ar) {
      w = h * ar;
    } else {
      h = w / ar;
    }
    final marco = Rect.fromCenter(center: size.center(Offset.zero), width: w, height: h);
    final fuera = Path()
      ..addRect(Offset.zero & size)
      ..addRect(marco)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(fuera, Paint()..color = const Color(0x99000000));
    canvas.drawRect(
      marco,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xCCFFFFFF),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
