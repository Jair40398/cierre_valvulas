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
const azulCobalto = Color(0xFF0056B3);
const negroCarbon = Color(0xFF1C1C1C);
const grisPlata = Color(0xFFCCCCCC);
const blancoPuro = Color(0xFFFFFFFF);
const azulCeleste = Color(0xFF2086E5);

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
      colorScheme: ColorScheme.fromSeed(seedColor: azulCobalto).copyWith(
        primary: azulCobalto,
        onPrimary: blancoPuro,
        primaryContainer: const Color(0xFFD6E7FA),
        onPrimaryContainer: negroCarbon,
        secondary: azulCeleste,
        tertiary: azulCeleste,
        surface: blancoPuro,
        onSurface: negroCarbon,
        onSurfaceVariant: const Color(0xFF4A4F55),
        surfaceContainerLow: const Color(0xFFF2F5F9),
        outline: grisPlata,
        outlineVariant: grisPlata,
      ),
      scaffoldBackgroundColor: blancoPuro,
      appBarTheme: const AppBarTheme(
        backgroundColor: azulCobalto,
        foregroundColor: blancoPuro,
        elevation: 0,
      ),
      useMaterial3: true,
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
    if (s != null) {
      setState(() => recs = (jsonDecode(s) as List).map((e) => Rec.fromJson(e)).toList());
    }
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
    if (mounted) setState(() => busy = false);
  }

  // Envia punto por punto (2 fotos + nombre del punto) y al final el reporte del dia.
  Future<void> compartirPorPuntos(List<Rec> lista, String rep) async {
    final gs = grupos(lista);
    final total = gs.length + 1;
    for (var i = 0; i < gs.length; i++) {
      final g = gs[i];
      final ok = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => AlertDialog(
          title: Text('Envío ${i + 1} de $total'),
          content: Text('${g.punto} · ${g.fotos.length} ${g.fotos.length == 1 ? 'foto' : 'fotos'}\n'
              'Elige el grupo de WhatsApp. Al terminar, vuelve a la app.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enviar')),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      await Share.shareXFiles(g.fotos.map((r) => XFile(r.path)).toList(), text: g.punto);
      if (!mounted) return;
    }
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: Text('Envío $total de $total'),
        content: const Text('Reporte general del día.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enviar')),
        ],
      ),
    );
    if (ok == true) await Share.share(rep);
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
      appBar: AppBar(title: const Text('Cierre de válvulas')),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  Text(
                    'Punto de inspección',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Selecciona la válvula que vas a revisar.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in puntos)
                        ChoiceChip(
                          label: Text(p),
                          selected: punto == p,
                          onSelected: (_) => setState(() => punto = p),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Card(
                    margin: EdgeInsets.zero,
                    color: scheme.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            cierrePendiente
                                ? Icons.pending_actions
                                : ultimo == null
                                    ? Icons.camera_alt_outlined
                                    : Icons.check_circle_outline,
                            color: cierrePendiente ? scheme.primary : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$punto · $estado',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 4),
                                Text(detalleEstado, style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Registrar foto',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Primero documenta la fuga; luego registra el cierre.',
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _botonAccion(
                          icon: Icons.water_drop_outlined,
                          titulo: 'Registrar inicio',
                          ayuda: 'Foto con fuga',
                          principal: !cierrePendiente,
                          enabled: !busy && !cierrePendiente,
                          onPressed: () => tomar(true),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _botonAccion(
                          icon: Icons.check_circle_outline,
                          titulo: 'Registrar cierre',
                          ayuda: 'Foto ya cerrada',
                          principal: cierrePendiente,
                          enabled: !busy && cierrePendiente,
                          onPressed: () => tomar(false),
                        ),
                      ),
                    ],
                  ),
                  if (busy) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                    const SizedBox(height: 4),
                    Text('Guardando foto…', style: Theme.of(context).textTheme.bodySmall),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Registros de hoy',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        '${lista.length}',
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (lista.isEmpty)
                    Card(
                      margin: EdgeInsets.zero,
                      color: scheme.surfaceContainerLow,
                      child: const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Todavía no hay fotos. Los registros aparecerán aquí.'),
                      ),
                    )
                  else
                    for (final r in lista.reversed)
                      Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        color: r.punto == punto ? scheme.surfaceContainerLow : scheme.surface,
                        child: ListTile(
                          leading: Icon(
                            r.inicio ? Icons.water_drop_outlined : Icons.check_circle_outline,
                            color: r.inicio ? scheme.primary : scheme.tertiary,
                          ),
                          title: Text('${r.inicio ? 'Inicio' : 'Cierre'} · ${r.punto}'),
                          subtitle: Text('${hm(r.t)}:${two(r.t.second)}'),
                          trailing: IconButton(
                            tooltip: 'Eliminar registro',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              setState(() => recs.remove(r));
                              await guardar();
                            },
                          ),
                        ),
                      ),
                ],
              ),
            ),
            _pieReporte(context, lista, rep),
          ],
        ),
      ),
    );
  }

  Widget _botonAccion({
    required IconData icon,
    required String titulo,
    required String ayuda,
    required bool principal,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    final contenido = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon),
        const SizedBox(height: 4),
        Text(titulo, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text(ayuda, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 82)),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );

    if (principal) {
      return FilledButton(onPressed: enabled ? onPressed : null, style: style, child: contenido);
    }
    return OutlinedButton(onPressed: enabled ? onPressed : null, style: style, child: contenido);
  }

  Widget _pieReporte(BuildContext context, List<Rec> lista, String rep) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Reporte de hoy', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 94),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                rep.isEmpty ? 'El resumen aparecerá aquí después de registrar una foto.' : rep,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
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
                  label: const Text('Copiar reporte'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed: lista.isEmpty
                      ? null
                      : () => compartirPorPuntos(lista, rep),
                  icon: const Icon(Icons.share_outlined),
                  label: const Text('Compartir'),
                ),
              ),
            ],
          ),
        ],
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
