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
    theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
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

  @override
  Widget build(BuildContext context) {
    final lista = hoy;
    final rep = reporte(lista);
    return Scaffold(
      appBar: AppBar(title: const Text('Cierre de válvulas')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(children: [
          Wrap(spacing: 8, children: [
            for (final p in puntos)
              ChoiceChip(label: Text(p), selected: punto == p, onSelected: (_) => setState(() => punto = p))
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: FilledButton.icon(
                    onPressed: busy ? null : () => tomar(true),
                    icon: const Icon(Icons.water_drop),
                    label: const Text('INICIO con fuga'))),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton.tonalIcon(
                    onPressed: busy ? null : () => tomar(false),
                    icon: const Icon(Icons.check_circle),
                    label: const Text('FINAL cerrado'))),
          ]),
          if (busy) const LinearProgressIndicator(),
          Expanded(
            child: ListView(children: [
              for (final r in lista)
                ListTile(
                  dense: true,
                  leading: Icon(r.inicio ? Icons.water_drop : Icons.check_circle),
                  title: Text('${r.punto} · ${r.inicio ? 'INICIO' : 'FINAL'}'),
                  subtitle: Text('${hm(r.t)}:${two(r.t.second)}'),
                  trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        setState(() => recs.remove(r));
                        await guardar();
                      }),
                )
            ]),
          ),
          Card(
              child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 170),
                  padding: const EdgeInsets.all(10),
                  child: SingleChildScrollView(
                      child: SelectableText(rep.isEmpty ? 'Sin fotos hoy' : rep)))),
          Row(children: [
            Expanded(
                child: OutlinedButton.icon(
                    onPressed: rep.isEmpty
                        ? null
                        : () {
                            Clipboard.setData(ClipboardData(text: rep));
                            ScaffoldMessenger.of(context)
                                .showSnackBar(const SnackBar(content: Text('Reporte copiado')));
                          },
                    icon: const Icon(Icons.copy),
                    label: const Text('Copiar'))),
            const SizedBox(width: 8),
            Expanded(
                child: FilledButton.icon(
                    onPressed: lista.isEmpty
                        ? null
                        : () => Share.shareXFiles(lista.map((r) => XFile(r.path)).toList(), text: rep),
                    icon: const Icon(Icons.share),
                    label: const Text('WhatsApp'))),
          ]),
        ]),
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
