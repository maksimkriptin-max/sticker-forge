import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

const int kSize = 512;
const int kFrames = 16;

enum Motion { bounce, shake, swing, pulse }

class StickerTheme {
  const StickerTheme(this.name, this.color, this.props, this.captions);
  final String name;
  final Color color;
  final List<String> props;
  final List<String> captions;
}

const themes = <StickerTheme>[
  StickerTheme('Айтишник', Color(0xFF1E293B), ['💻', '☕', '🐞'], ['Работает!', 'Это фича', 'Деплой в пятницу']),
  StickerTheme('Повар', Color(0xFFB45309), ['🍳', '🔪', '🍅'], ['Кушать подано', 'Пальчики оближешь', 'Ой, подгорело']),
  StickerTheme('Брутал', Color(0xFF27272A), ['🔥', '💪', '🏍️'], ['Без вариантов', 'Я решил', 'Легко']),
  StickerTheme('Кокетство', Color(0xFFBE185D), ['💋', '✨', '🌸'], ['Ну привет', 'Это я-то?', 'Соскучился?']),
  StickerTheme('Эмоции', Color(0xFF7C3AED), ['😂', '😱', '🥺'], ['АХАХА', 'ЧТО?!', 'Ну пожалуйста']),
  StickerTheme('Офис', Color(0xFF1D4ED8), ['📎', '📊', '☕'], ['Созвон?', 'Уже делаю', 'Домой хочу']),
  StickerTheme('Спорт', Color(0xFF15803D), ['⚽', '🏋️', '🏆'], ['Погнали!', 'Ещё разок', 'Чемпион']),
  StickerTheme('Геймер', Color(0xFF4C1D95), ['🎮', '🕹️', '👾'], ['Ещё катку', 'GG', 'Лагает!']),
  StickerTheme('Вечеринка', Color(0xFFC2410C), ['🎉', '🎶', '🥳'], ['Туса!', 'Танцуем', 'Я в деле']),
  StickerTheme('Романтика', Color(0xFF9F1239), ['❤️', '🌹', '💌'], ['Люблю', 'Обнимаю', 'Это тебе']),
  StickerTheme('Рыбалка', Color(0xFF0E7490), ['🎣', '🐟', '🌊'], ['Клюёт!', 'Вот такая!', 'Тишина...']),
  StickerTheme('Новый год', Color(0xFF065F46), ['🎄', '🎁', '❄️'], ['С Новым годом!', 'Где подарки?', 'Оливье готов']),
];

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Sticker Forge',
        theme: ThemeData(colorSchemeSeed: Colors.deepPurple, useMaterial3: true),
        home: const Home(),
      );
}

/// Простой офлайн «мультфильтр»: сглаживание, меньше цветов, тёмные контуры.
Uint8List cartoonize(Uint8List bytes) {
  var src = img.decodeImage(bytes)!;
  src = img.bakeOrientation(src);
  src = img.copyResizeCropSquare(src, size: 360);
  src = img.gaussianBlur(src, radius: 2);
  final out = img.Image(width: 360, height: 360);
  num lum(int x, int y) => img.getLuminance(src.getPixel(x, y));
  int q(num v) => ((v / 48).floor() * 48 + 24).clamp(0, 255);
  for (var y = 0; y < 360; y++) {
    for (var x = 0; x < 360; x++) {
      final edge = x < 359 &&
          y < 359 &&
          (lum(x, y) - lum(x + 1, y)).abs() + (lum(x, y) - lum(x, y + 1)).abs() > 18;
      final p = src.getPixel(x, y);
      if (edge) {
        out.setPixelRgb(x, y, 30, 24, 40);
      } else {
        out.setPixelRgb(x, y, q(p.r), q(p.g), q(p.b));
      }
    }
  }
  return img.encodePng(out);
}

Uint8List encodeGif(List<Uint8List> frames) {
  final encoder = img.GifEncoder(repeat: 0);
  for (final f in frames) {
    final frame = img.Image.fromBytes(
      width: kSize,
      height: kSize,
      bytes: Uint8List.fromList(f).buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    encoder.addFrame(frame, duration: 12);
  }
  return encoder.finish()!;
}

void drawText(Canvas c, String text, Offset center, double size, {bool outline = false}) {
  TextPainter build(Paint? stroke) => TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            foreground: stroke,
            color: stroke == null ? Colors.white : null,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 490);
  if (outline) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeJoin = StrokeJoin.round
      ..color = Colors.black;
    final s = build(stroke);
    s.paint(c, center - Offset(s.width / 2, s.height / 2));
  }
  final t = build(null);
  t.paint(c, center - Offset(t.width / 2, t.height / 2));
}

Future<ui.Image> renderFrame(
    ui.Image face, StickerTheme theme, int variant, double t, bool background) {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder);
  if (background) {
    c.drawRect(const Rect.fromLTWH(0, 0, 512, 512), Paint()..color = theme.color);
  }
  final wave = sin(t * 2 * pi);
  final motion = Motion.values[(themes.indexOf(theme) + variant) % Motion.values.length];
  var dx = 0.0, dy = 0.0, angle = 0.0, scale = 1.0;
  switch (motion) {
    case Motion.bounce:
      dy = -30 * sin(t * 2 * pi).abs();
    case Motion.shake:
      dx = 16 * sin(t * 8 * pi);
    case Motion.swing:
      angle = 0.18 * wave;
    case Motion.pulse:
      scale = 1 + 0.08 * wave;
  }

  c.save();
  c.translate(256 + dx, 230 + dy);
  c.rotate(angle);
  c.scale(scale);
  const r = 160.0;
  c.drawCircle(Offset.zero, r + 14, Paint()..color = Colors.white);
  c.save();
  c.clipPath(Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)));
  c.drawImageRect(
    face,
    Rect.fromLTWH(0, 0, face.width.toDouble(), face.height.toDouble()),
    Rect.fromCircle(center: Offset.zero, radius: r),
    Paint()..filterQuality = FilterQuality.medium,
  );
  c.restore();
  c.restore();

  for (var i = 0; i < theme.props.length; i++) {
    final a = t * 2 * pi / theme.props.length + i * 2 * pi / theme.props.length - pi / 2;
    drawText(c, theme.props[(i + variant) % theme.props.length],
        Offset(256 + 205 * cos(a), 230 + 180 * sin(a)), 60);
  }
  drawText(c, theme.captions[variant], Offset(256, 452 - 6 * wave.abs()), 48, outline: true);
  return recorder.endRecording().toImage(kSize, kSize);
}

class Sticker {
  Sticker(this.gif, this.png, this.name);
  final Uint8List gif;
  final Uint8List png;
  final String name;
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  ui.Image? face;
  Uint8List? preview;
  StickerTheme theme = themes.first;
  final stickers = <Sticker>[];
  bool busy = false;

  Future<void> run(Future<void> Function() job) async {
    setState(() => busy = true);
    try {
      await job();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> pick(ImageSource source) => run(() async {
        final file = await ImagePicker().pickImage(source: source, maxWidth: 1024, maxHeight: 1024);
        if (file == null) return;
        final png = await compute(cartoonize, await file.readAsBytes());
        final codec = await ui.instantiateImageCodec(png);
        face = (await codec.getNextFrame()).image;
        preview = png;
        stickers.clear();
      });

  Future<void> generate() => run(() async {
        stickers.clear();
        final current = theme;
        for (var v = 0; v < current.captions.length; v++) {
          final frames = <Uint8List>[];
          for (var i = 0; i < kFrames; i++) {
            final image = await renderFrame(face!, current, v, i / kFrames, true);
            final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
            frames.add(data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
            image.dispose();
          }
          final still = await renderFrame(face!, current, v, 0, false);
          final png = await still.toByteData(format: ui.ImageByteFormat.png);
          still.dispose();
          final gif = await compute(encodeGif, frames);
          stickers.add(Sticker(gif, png!.buffer.asUint8List(), 'sticker_${themes.indexOf(current)}_$v'));
          if (mounted) setState(() {});
        }
      });

  Future<void> share(Uint8List bytes, String name) async {
    final file = File('${Directory.systemTemp.path}/$name');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles([XFile(file.path)]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Sticker Forge')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (preview != null)
              Center(child: ClipOval(child: Image.memory(preview!, width: 160, height: 160))),
            const Text('Держите лицо по центру кадра', textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: busy ? null : () => pick(ImageSource.camera),
                  child: const Text('Камера'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => pick(ImageSource.gallery),
                  child: const Text('Галерея'),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final t in themes)
                  ChoiceChip(
                    label: Text(t.name),
                    selected: t == theme,
                    onSelected: busy ? null : (_) => setState(() => theme = t),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy || face == null ? null : generate,
              child: const Text('Создать стикеры'),
            ),
            if (busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
            for (final s in stickers)
              Card(
                child: Column(children: [
                  Image.memory(s.gif, height: 260, gaplessPlayback: true),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    TextButton(
                      onPressed: () => share(s.gif, '${s.name}.gif'),
                      child: const Text('Отправить GIF'),
                    ),
                    TextButton(
                      onPressed: () => share(s.png, '${s.name}.png'),
                      child: const Text('PNG-стикер'),
                    ),
                  ]),
                ]),
              ),
          ],
        ),
      );
}
