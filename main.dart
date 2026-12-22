import 'dart:io';
import 'package:flutter/material.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:gal/gal.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

void main() => runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: const Home(),
    ));

const sizes = {
  '4:5 (1080×1350)': (1080, 1350),
  '9:16 (1080×1920)': (1080, 1920),
  '1:1 (1080×1080)': (1080, 1080),
  '16:9 (1920×1080)': (1920, 1080),
};

const modes = {
  'blur': 'পুরোটা থাকবে, ঝাপসা ব্যাকগ্রাউন্ড',
  'black': 'পুরোটা থাকবে, কালো বর্ডার',
  'white': 'পুরোটা থাকবে, সাদা বর্ডার',
  'crop': 'ফ্রেম ভরে যাবে (কিছু অংশ কাটবে)',
};

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  String size = sizes.keys.first;
  String mode = 'blur';
  String status = '';
  List<XFile> files = [];
  bool busy = false;

  String filter(int w, int h) {
    final fit =
        'scale=$w:$h:force_original_aspect_ratio=decrease:force_divisible_by=2';
    final fill =
        'scale=$w:$h:force_original_aspect_ratio=increase,crop=$w:$h';
    if (mode == 'crop') return '[0:v]$fill,setsar=1[v]';
    if (mode == 'blur') {
      return '[0:v]split[a][b];[a]$fill,gblur=sigma=30[bg];[b]$fit[fg];'
          '[bg][fg]overlay=(W-w)/2:(H-h)/2,setsar=1[v]';
    }
    return '[0:v]$fit,pad=$w:$h:(ow-iw)/2:(oh-ih)/2:$mode,setsar=1[v]';
  }

  Future<void> pick() async {
    final picked = await ImagePicker().pickMultipleMedia();
    if (picked.isNotEmpty) setState(() => files = picked);
  }

  Future<void> convert() async {
    setState(() => busy = true);
    final (w, h) = sizes[size]!;
    final dir = await getTemporaryDirectory();
    var done = 0;

    for (var i = 0; i < files.length; i++) {
      setState(() => status = 'কাজ চলছে: ${i + 1}/${files.length}');
      final input = files[i].path;
      final isImage = RegExp(r'\.(jpe?g|png|webp|heic|bmp)$',
              caseSensitive: false)
          .hasMatch(input);
      final out = '${dir.path}/out_${DateTime.now().millisecondsSinceEpoch}'
          '.${isImage ? 'jpg' : 'mp4'}';

      final session = await FFmpegKit.executeWithArguments([
        '-y', '-i', input,
        '-filter_complex', filter(w, h),
        '-map', '[v]',
        if (isImage) ...['-frames:v', '1', '-q:v', '2']
        else ...[
          '-map', '0:a?', '-c:v', 'libx264', '-preset', 'veryfast',
          '-crf', '20', '-pix_fmt', 'yuv420p', '-c:a', 'aac',
        ],
        out,
      ]);

      if (ReturnCode.isSuccess(await session.getReturnCode())) {
        try {
          isImage ? await Gal.putImage(out) : await Gal.putVideo(out);
          done++;
        } catch (e) {
          debugPrint('Save failed: $e');
        }
        await File(out).delete();
      }
    }

    setState(() {
      busy = false;
      status = '$done/${files.length} টি ফাইল গ্যালারিতে সেভ হয়েছে';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ভিডিও ও ফটো রিসাইজার')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('১. আউটপুট সাইজ'),
          DropdownButton<String>(
            isExpanded: true,
            value: size,
            items: [
              for (final s in sizes.keys)
                DropdownMenuItem(value: s, child: Text(s))
            ],
            onChanged: busy ? null : (v) => setState(() => size = v!),
          ),
          const SizedBox(height: 16),
          const Text('২. কীভাবে বসবে'),
          DropdownButton<String>(
            isExpanded: true,
            value: mode,
            items: [
              for (final m in modes.entries)
                DropdownMenuItem(value: m.key, child: Text(m.value))
            ],
            onChanged: busy ? null : (v) => setState(() => mode = v!),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: busy ? null : pick,
            child: Text('৩. ফটো/ভিডিও বাছুন (${files.length})'),
          ),
          for (final f in files) Text(f.name),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy || files.isEmpty ? null : convert,
            child: const Text('কনভার্ট করুন'),
          ),
          if (busy) const LinearProgressIndicator(),
          Text(status),
        ],
      ),
    );
  }
}
