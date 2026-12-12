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
      await Share.shareXFiles(g.fotos.map((r) => XFile(r.path)).toList(), text: 'Desaguado ${g.punto}');
      if (!mounted) return;
    }
    final item = EnvioItem.reporte();
    if (await confirmarEnvio(context, item)) await Share.share(rep);
  }

  // Comparte solo un punto (sus 1 o 2 fotos), sin pasar por los demas.
  Future<void> compartirGrupo(Grupo g) async {
    final item = EnvioItem.fotos(g.punto, g.fotos.length);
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
            for (final g in grupos(lista).reversed)
              Dismissible(
                key: ValueKey(g.fotos.first.path),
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
                onDismissed: (_) async {
                  for (final r in g.fotos) {
                    await eliminar(r);
                  }
                },
                child: Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: g.punto == punto ? celesteSuave : blancoPuro,
                  child: ListTile(
                    leading: Icon(
                      g.fotos.length == 2
                          ? Icons.check_circle_outline
                          : (g.fotos.first.inicio ? Icons.pending_actions : Icons.error_outline),
                      color: g.fotos.length == 2
                          ? azulCobalto
                          : (g.fotos.first.inicio ? azulCeleste : Colors.orange),
                    ),
                    title: Text('${g.punto} · ${g.fotos.length} ${g.fotos.length == 1 ? 'foto' : 'fotos'}'),
                    subtitle: Text(
                      g.fotos.map((r) => '${r.inicio ? 'Inicio' : 'Cierre'} ${hm(r.t)}:${two(r.t.second)}').join(' · '),
                    ),
                    trailing: IconButton(
                      tooltip: 'Compartir ${g.punto}',
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => compartirGrupo(g),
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

  // Sistema de espacios: 16 de margen, 12 entre bloques, radio 16 en todas las tarjetas.
  static const double _gap = 12;

  String _etiquetaEstado(int e) => switch (e) { 1 => 'Pendiente', 2 => 'Cerrada', _ => 'Sin iniciar' };
  Color _colorEstado(int e) => switch (e) { 1 => azulCeleste, 2 => azulCobalto, _ => textoSuave };

  // 1) Elegir punto: 4 casillas iguales que ya muestran el estado de cada válvula.
  Widget _selectorPuntos() {
    return Row(
      children: [
        for (var i = 0; i < puntos.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: _casillaPunto(puntos[i])),
        ],
      ],
    );
  }

  Widget _casillaPunto(String p) {
    final sel = punto == p;
    final e = _estadoPunto(p);
    return Material(
      color: sel ? cobaltoSuave : blancoPuro,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: sel ? azulCobalto : grisPlata, width: sel ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => punto = p),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Text(
                p,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: sel ? azulCobalto : negroCarbon,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                child: Text(
                  _etiquetaEstado(e),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _colorEstado(e),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 2) Tarjeta del punto elegido: estado + qué hacer + el botón de acción, todo junto.
  Widget _tarjetaPunto(Rec? ultimo, bool cierrePendiente, String estado, String detalle) {
    final tema = Theme.of(context).textTheme;
    final e = cierrePendiente ? 1 : (ultimo == null ? 0 : 2);
    final acento = e == 1 ? azulCeleste : (e == 2 ? azulCobalto : grisPlata);
    final icono = e == 1 ? Icons.pending_actions : (e == 2 ? Icons.check_circle_outline : Icons.camera_alt_outlined);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: blancoPuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: e == 0 ? grisPlata : acento, width: e == 0 ? 1 : 1.6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: e == 0 ? fondoApp : (e == 1 ? celesteSuave : cobaltoSuave),
                  shape: BoxShape.circle,
                ),
                child: Icon(icono, color: e == 0 ? textoSuave : acento),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(punto, style: tema.titleLarge?.copyWith(fontWeight: FontWeight.w800, height: 1.1)),
                    Text(estado,
                        style: tema.labelLarge?.copyWith(color: _colorEstado(e), fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text(detalle, style: tema.bodyMedium?.copyWith(color: textoSuave)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : () => tomar(!cierrePendiente),
            icon: Icon(cierrePendiente ? Icons.check_circle_outline : Icons.water_drop_outlined),
            label: Text(
              cierrePendiente ? 'Registrar cierre' : 'Registrar inicio',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
          if (busy) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(color: azulCeleste, backgroundColor: celesteSuave),
            const SizedBox(height: 4),
            Text('Guardando foto…', style: tema.bodySmall?.copyWith(color: textoSuave)),
          ],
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
      _tarjetaPunto(ultimo, cierrePendiente, estado, detalleEstado),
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

  // 3) Reporte: una sola caja con el mismo estilo que las demás tarjetas.
  Widget _cajaReporte(BuildContext context, String rep) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: blancoPuro,
        borderRadius: BorderRadius.circular(16),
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
            onPressed: lista.isEmpty ? null : () => compartirPorPuntos(lista, rep),
            icon: const Icon(Icons.share_outlined),
            label: const FittedBox(child: Text('Enviar por WhatsApp')),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: OutlinedButton.icon(
            onPressed: rep.isEmpty
                ? null
                : () {
                    Clipboard.setData(ClipboardData(text: rep));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Reporte copiado')),
                    );
                  },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copiar'),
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
