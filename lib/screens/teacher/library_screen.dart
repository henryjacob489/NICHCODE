import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../../core/print_service.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';
import 'ai_studio_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final items = appState.saved;
        return Scaffold(
          appBar: AppBar(title: const Text('My Library')),
          body: items.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Nothing saved yet.\nGenerate a lesson note, plan or exam in AI Studio and save it here.', textAlign: TextAlign.center, style: TextStyle(color: muted))))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  ...items.map((m) => Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(m.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text('${kindLabel(m.kind)} • ${m.className}'),
                          trailing: PopupMenuButton<String>(
                            onSelected: (String value) {
                              if (value == 'print') {
                                _printMaterial(context, m);
                              }
                            },
                            itemBuilder: (BuildContext context) => [
                              const PopupMenuItem<String>(
                                value: 'print',
                                child: Row(
                                  children: [
                                    Icon(Icons.print, size: 20),
                                    SizedBox(width: 8),
                                    Text('Print'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreviewScreen(material: m))),
                        ),
                      )),
                ]),
        );
      },
    );
  }

  Future<void> _printMaterial(BuildContext context, TeachingMaterial material) async {
    // Build a simple PDF from the teaching material
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          final lines = material.content.split('\n');
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                '${material.title} • ${material.subject}',
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
              ),
              pw.SizedBox(height: 10),
              ...lines.map((line) => pw.Text(line, style: pw.TextStyle(fontSize: 14))),
              pw.SizedBox(height: 20),
              pw.Text('Class: ${material.className}', style: pw.TextStyle(fontSize: 12)),
              pw.Text('Topic: ${material.topic}', style: pw.TextStyle(fontSize: 12)),
              pw.Text('Kind: ${kindLabel(material.kind)}', style: pw.TextStyle(fontSize: 12)),
              pw.Text('Generated: ${material.createdAt.toString().split(' ').first}', style: pw.TextStyle(fontSize: 12)),
            ],
          );
        },
      ),
    );

    final bytes = await pdf.save();

    // Use the print service to print or save the PDF
    final printed = await printOrSavePdf(bytes, '${material.title}.pdf');

    if (context.mounted) {
      if (printed.message != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(printed.message!)),
        );
      } else if (printed.path != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('PDF saved to: ${printed.path}')),
        );
      } else if (printed.dialogOpened) {
        // Android print dialog was opened - no message needed
      }
    }
  }
}