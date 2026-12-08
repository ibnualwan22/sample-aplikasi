import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/markaz_theme.dart';

class SantriFileView extends StatefulWidget {
  const SantriFileView({
    super.key,
    required this.title,
    required this.bytes,
    required this.type,
    required this.filename,
    this.exportPng = false,
  });
  final String title, type, filename;
  final Uint8List bytes;
  final bool exportPng;
  @override
  State<SantriFileView> createState() => _FileView();
}

class _FileView extends State<SantriFileView> {
  bool busy = false;

  Future<void> save(bool png) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final outBytes = png
          ? await (await Printing.raster(widget.bytes, pages: [0], dpi: 200)
                  .first)
              .toPng()
          : widget.bytes;
      final outName =
          png ? '${widget.filename.split('.').first}.png' : widget.filename;
      final outMime = png ? 'image/png' : widget.type;

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final saved = await const MethodChannel('markaz/documents')
            .invokeMethod<bool>('save', {
          'name': outName,
          'mime': outMime,
          'bytes': outBytes,
        });
        if (mounted && saved == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                png
                    ? 'Gambar PNG berhasil disimpan.'
                    : 'Dokumen PDF berhasil disimpan.',
              ),
            ),
          );
        }
      } else if (!png) {
        await Printing.sharePdf(bytes: outBytes, filename: outName);
      } else {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/$outName');
        await file.writeAsBytes(outBytes);
        await SharePlus.instance.share(
          ShareParams(files: [XFile(file.path, mimeType: outMime)]),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyimpan dokumen. Coba lagi.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canSave = !kIsWeb;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (canSave)
            PopupMenuButton<bool>(
              tooltip: 'Unduh dokumen',
              enabled: !busy,
              onSelected: save,
              icon: const Icon(Icons.download_outlined),
              itemBuilder: (_) => [
                const PopupMenuItem(value: false, child: Text('Unduh PDF')),
                if (widget.exportPng)
                  const PopupMenuItem(value: true, child: Text('Unduh PNG')),
              ],
            ),
        ],
      ),
      bottomNavigationBar: canSave
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: busy ? null : () => save(false),
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: Text(busy ? 'Menyiapkan...' : 'Unduh PDF'),
                      ),
                    ),
                    if (widget.exportPng) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy ? null : () => save(true),
                          icon: const Icon(Icons.image_outlined),
                          label: const Text('Unduh PNG'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            )
          : null,
      body: widget.type == 'application/pdf'
          ? PdfPreview(
              actionBarTheme: const PdfActionBarTheme(
                backgroundColor: MarkazColors.tint,
                iconColor: MarkazColors.ink,
              ),
              build: (_) => widget.bytes,
              pdfFileName: widget.filename,
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
              allowPrinting: false,
              allowSharing: false,
            )
          : Center(child: InteractiveViewer(child: Image.memory(widget.bytes))),
    );
  }
}
