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

// Paleta valve-color-palette
const azulCobalto = Color(0xFF0056B3); // acción principal, cierre hecho
const negroCarbon = Color(0xFF1C1C1C); // texto
const grisPlata = Color(0xFFCCCCCC); // bordes y divisores
const blancoPuro = Color(0xFFFFFFFF); // superficies
const azulCeleste = Color(0xFF2086E5); // acento: inicio / pendiente
// Tonos derivados de la paleta (misma familia, solo más claros)
const cobaltoSuave = Color(0xFFD6E7FA);
const celesteSuave = Color(0xFFE6F1FC);
const fondoApp = Color(0xFFF3F6FA);
const textoSuave = Color(0xFF4A4F55);

const puntos = ['N01', 'T01', 'PM01', 'M01'];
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
        backgroundColor: azulCobalto,
        foregroundColor: blancoPuro,
        elevation: 0,
        scrolledUnderElevation: 0,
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
  Rec(this.punto, this.inicio, this.t, this.path);
  Map<String, dynamic> toJson() => {'p': punto, 'i': inicio, 't': t.toIso8601String(), 'f': path};
  factory Rec.fromJson(Map<String, dynamic> j) => Rec(j['p'], j['i'], DateTime.parse(j['t']), j['f']);
}

// Pega la hora (con segundos) en la esquina, como la foto original.
String sellar(Map<String, String> a) {
  var im = img.decodeJpg(File(a['src']!).readAsBytesSync())!;
  im = img.bakeOrientation(im);
  im = img.copyResize(im, width: 1440);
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
      l.add('${p[0].punto} | ${hm(t0)} → ${hm(base.add(Duration(seconds: s)))} | ${dur(s)}');
    }
    return l.join('\n');
  }
  final m = pares.where((p) => p[0].t.hour < 12).toList();
  final t = pares.where((p) => p[0].t.hour >= 12).toList();
  final out = <String>[];
  if (m.isNotEmpty) out.add(tabla('MAÑANA', m));
  if (t.isNotEmpty) out.add(tabla('TARDE', t));
  var s = out.join('\n\n');
  if (avisos.isNotEmpty) s += '${s.isEmpty ? '' : '\n\n'}${avisos.map((a) => '- $a').join('\n')}';
  return s;
}

// Grupos para enviar: por cada punto, sus 2 fotos (inicio, final) en orden cronologico.
// Si una foto queda sin par, se envia sola igual.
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
  String punto = 'N01';
  List<Rec> recs = [];
  bool busy = false;
  int pagina = 0;

  @override
  void initState() {
    super.initState();
    cargar();
  }

  List<Rec> get hoy {
    final n = DateTime.now();
    return recs.where((r) => r.t.year == n.year && r.t.month == n.month && r.t.day == n.day).toList()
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

  Future<void> tomar(bool inicio) async {
    final tipo = inicio ? 'INICIO' : 'FINAL';
    final r = await Navigator.push<Map>(
        context, MaterialPageRoute(builder: (_) => CamPage(titulo: '$punto · $tipo')));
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
    recs.add(Rec(punto, inicio, t, dst));
    await guardar();
    if (mounted) {
      setState(() => busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Foto de ${inicio ? 'inicio' : 'cierre'} guardada')),
      );
    }
  }

  Future<void> eliminar(Rec r) async {
    final indice = recs.indexOf(r);
    if (indice < 0) return;
    setState(() => recs.remove(r));
    await guardar();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Registro de ${r.punto} eliminado'),
        action: SnackBarAction(
          label: 'Deshacer',
          onPressed: () async {
            setState(() => recs.insert(indice > recs.length ? recs.length : indice, r));
            await guardar();
          },
        ),
      ),
    );
  }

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

  // Envia punto por punto (2 fotos + nombre del punto) y al final el reporte del dia.
  Future<void> compartirPorPuntos(List<Rec> lista, String rep) async {
    final gs = grupos(lista);
    for (final g in gs) {
      final item = EnvioItem.fotos(g.punto, g.fotos.length);
      if (!await confirmarEnvio(context, item) || !mounted) return;
      await Share.shareXFiles(g.fotos.map((r) => XFile(r.path)).toList(), text: g.punto);
      if (!mounted) return;
    }
    final item = EnvioItem.reporte();
    if (await confirmarEnvio(context, item)) await Share.share(rep);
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
            : 'Cerrada';
    final detalleEstado = cierrePendiente
        ? 'Inicio registrado a $horaUltimo. Toma la foto cuando la válvula quede cerrada.'
        : ultimo == null
            ? 'Registra una foto del punto $punto con fuga para comenzar.'
            : 'Último cierre a $horaUltimo. Puedes iniciar otra revisión.';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cierre de válvulas'),
      ),
      body: SafeArea(
        top: false,
        child: pagina == 0
            ? _pantallaRegistrar(lista, rep, ultimo, cierrePendiente, estado, detalleEstado)
            : _pantallaRegistros(lista, scheme),
      ),
      floatingActionButton: pagina == 1
          ? FloatingActionButton.extended(
              onPressed: busy ? null : () => mostrarRegistro(cierrePendiente),
              icon: const Icon(Icons.add),
              label: const Text('Registrar foto'),
            )
          : null,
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

  Widget _pantallaRegistros(List<Rec> lista, ColorScheme scheme) {
    return RefreshIndicator(
      onRefresh: cargar,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Registros de hoy', style: Theme.of(context).textTheme.titleMedium),
              ),
              Text('${lista.length}', style: Theme.of(context).textTheme.labelLarge),
            ],
          ),
          const SizedBox(height: 8),
          if (lista.isEmpty)
            Card(
              margin: EdgeInsets.zero,
              color: scheme.surfaceContainerLow,
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text('Todavía no hay fotos. Desliza hacia abajo para actualizar.'),
              ),
            )
          else
            for (final r in lista.reversed)
              Dismissible(
                key: ValueKey(r.path),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.delete_outline, color: scheme.onErrorContainer),
                ),
                onDismissed: (_) => eliminar(r),
                child: Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: r.punto == punto ? celesteSuave : blancoPuro,
                  child: ListTile(
                    leading: Icon(
                      r.inicio ? Icons.water_drop_outlined : Icons.check_circle_outline,
                      color: r.inicio ? azulCeleste : azulCobalto,
                    ),
                    title: Text('${r.inicio ? 'Inicio' : 'Cierre'} · ${r.punto}'),
                    subtitle: Text('${hm(r.t)}:${two(r.t.second)}'),
                    trailing: IconButton(
                      tooltip: 'Eliminar registro',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => eliminar(r),
                    ),
                  ),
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
    return r.last.inicio ? 1 : 2;
  }

  Widget _selectorPuntos() {
    return Row(
      children: [
        for (var i = 0; i < puntos.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: ChoiceChip(
              showCheckmark: false,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
              labelPadding: EdgeInsets.zero,
              selected: punto == puntos[i],
              selectedColor: cobaltoSuave,
              backgroundColor: blancoPuro,
              side: BorderSide(
                color: punto == puntos[i] ? azulCobalto : grisPlata,
                width: punto == puntos[i] ? 1.6 : 1,
              ),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: (_) => setState(() => punto = puntos[i]),
              label: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: switch (_estadoPunto(puntos[i])) {
                        1 => azulCeleste,
                        2 => azulCobalto,
                        _ => grisPlata,
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    puntos[i],
                    style: TextStyle(
                      fontWeight: punto == puntos[i] ? FontWeight.w700 : FontWeight.w500,
                      color: punto == puntos[i] ? azulCobalto : negroCarbon,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _tarjetaEstado(Rec? ultimo, bool cierrePendiente, String estado, String detalle) {
    final tema = Theme.of(context).textTheme;
    final cerrada = !cierrePendiente && ultimo != null;
    final fondo = cerrada ? azulCobalto : (cierrePendiente ? celesteSuave : blancoPuro);
    final borde = cerrada ? azulCobalto : (cierrePendiente ? azulCeleste : grisPlata);
    final textoColor = cerrada ? blancoPuro : negroCarbon;
    final iconoFondo = cerrada ? const Color(0x2EFFFFFF) : (cierrePendiente ? azulCeleste : fondoApp);
    final iconoColor = cerrada ? blancoPuro : (cierrePendiente ? blancoPuro : textoSuave);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borde, width: cierrePendiente ? 1.6 : 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: iconoFondo, shape: BoxShape.circle),
            child: Icon(
              cerrada
                  ? Icons.check_circle_outline
                  : (cierrePendiente ? Icons.pending_actions : Icons.camera_alt_outlined),
              color: iconoColor,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$punto · $estado',
                  style: tema.titleSmall?.copyWith(color: textoColor, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  detalle,
                  style: tema.bodySmall?.copyWith(color: cerrada ? blancoPuro : textoSuave),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _pantallaRegistrar(List<Rec> lista, String rep, Rec? ultimo, bool cierrePendiente,
      String estado, String detalleEstado) {
    final tema = Theme.of(context).textTheme;
    final arriba = <Widget>[
      Text('¿Qué válvula vas a revisar?',
          style: tema.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      _selectorPuntos(),
      const SizedBox(height: 14),
      _tarjetaEstado(ultimo, cierrePendiente, estado, detalleEstado),
      const SizedBox(height: 16),
      FilledButton.icon(
        onPressed: busy ? null : () => tomar(!cierrePendiente),
        icon: Icon(cierrePendiente ? Icons.check_circle_outline : Icons.water_drop_outlined),
        label: Text(
          cierrePendiente ? 'Registrar cierre de $punto' : 'Registrar inicio de $punto',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      if (busy) ...[
        const SizedBox(height: 10),
        const LinearProgressIndicator(color: azulCeleste, backgroundColor: celesteSuave),
        const SizedBox(height: 4),
        Text('Guardando foto…', style: tema.bodySmall?.copyWith(color: textoSuave)),
      ],
      const SizedBox(height: 16),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        // Pantalla alta: el reporte ocupa todo el espacio libre. Pantalla baja: se hace scroll.
        if (box.maxHeight < 640) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            children: [
              ...arriba,
              SizedBox(height: 380, child: _pieReporte(context, lista, rep)),
            ],
          );
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...arriba,
              Expanded(child: _pieReporte(context, lista, rep)),
            ],
          ),
        );
      },
    );
  }

  // Vista previa del reporte con jerarquía visual (lo copiado/enviado sigue siendo el texto plano).
  Widget _vistaReporte(BuildContext context, String rep) {
    final base = Theme.of(context).textTheme.bodyMedium?.copyWith(color: negroCarbon, height: 1.5);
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
        st = base?.copyWith(color: azulCeleste, fontWeight: FontWeight.w600);
      }
      spans.add(TextSpan(text: txt + (i < lineas.length - 1 ? '\n' : ''), style: st));
    }
    return SelectableText.rich(TextSpan(children: spans));
  }

  Widget _pieReporte(BuildContext context, List<Rec> lista, String rep) {
    final tema = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.description_outlined, size: 20, color: azulCobalto),
                const SizedBox(width: 8),
                Text('Reporte de hoy', style: tema.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                constraints: const BoxConstraints(minHeight: 96),
                decoration: BoxDecoration(
                  color: fondoApp,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: grisPlata),
                ),
                child: SingleChildScrollView(
                  child: SizedBox(width: double.infinity, child: _vistaReporte(context, rep)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: lista.isEmpty ? null : () => compartirPorPuntos(lista, rep),
              icon: const Icon(Icons.share_outlined),
              label: const Text('Compartir por WhatsApp'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: rep.isEmpty
                  ? null
                  : () {
                      Clipboard.setData(ClipboardData(text: rep));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Reporte copiado')),
                      );
                    },
              icon: const Icon(Icons.copy_outlined),
              label: const Text('Copiar reporte'),
            ),
          ],
        ),
      ),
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
      c = CameraController(cams.first, ResolutionPreset.high, enableAudio: false);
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
      body: Center(child: ok ? CameraPreview(c!) : const CircularProgressIndicator()),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
      floatingActionButton: ok
          ? FloatingActionButton.large(onPressed: foto, child: const Icon(Icons.camera_alt))
          : null,
    );
  }
}
