import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'api.dart';

void main() {
  runApp(const StudyMateApp());
}

class StudyMateApp extends StatelessWidget {
  const StudyMateApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StudyMate',
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue), useMaterial3: true),
      home: const HomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late StudyMateApi api;
  final serverCtrl = TextEditingController(text: 'http://localhost:8000');

  String backend = 'granite';
  int topK = 6;
  String? selectedPdf;
  int selectedPage = 1;
  String pageText = '';

  final questionCtrl = TextEditingController();
  String? answerText;
  double? confidence;
  List<dynamic> passages = [];

  List<String> pdfs = [];
  bool busy = false;

  @override
  void initState() {
    super.initState();
    api = StudyMateApi(baseUrl: serverCtrl.text);
    serverCtrl.addListener(() {
      setState(() => api = StudyMateApi(baseUrl: serverCtrl.text));
    });
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => busy = true);
    try {
      final h = await api.health();
      final l = await api.listPdfs();
      setState(() {
        pdfs = l;
        selectedPdf ??= l.isNotEmpty ? l.first : null;
      });
      if (selectedPdf != null) {
        await _loadPageText();
      }
    } catch (e) {
      debugPrint('refresh error: $e');
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> _loadPageText() async {
    if (selectedPdf == null) return;
    try {
      final t = await api.getPageText(selectedPdf!, selectedPage);
      setState(() => pageText = t);
    } catch (e) {
      setState(() => pageText = '');
    }
  }

  Future<void> _upload() async {
    final res = await FilePicker.platform.pickFiles(allowMultiple: true, type: FileType.custom, allowedExtensions: ['pdf']);
    if (res == null || res.files.isEmpty) return;
    final files = res.paths.whereType<String>().map((p) => File(p)).toList();
    setState(() => busy = true);
    try {
      await api.uploadPdfs(files);
      final l = await api.listPdfs();
      setState(() {
        pdfs = l;
        selectedPdf ??= l.isNotEmpty ? l.first : null;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> _ingest() async {
    setState(() => busy = true);
    try {
      await api.ingest();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Ingest complete')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ingest failed: $e')));
    } finally {
      setState(() => busy = false);
    }
  }

  Future<void> _ask({bool focus = false}) async {
    final q = questionCtrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      busy = true;
      answerText = null;
      confidence = null;
      passages = [];
    });
    try {
      final resp = await api.answer(
        question: focus && selectedPdf != null ? '(Focus on $selectedPdf:$selectedPage) $q' : q,
        backend: backend,
        topK: topK,
        focusFile: focus ? selectedPdf : null,
        focusPage: focus ? selectedPage : null,
      );
      setState(() {
        answerText = resp['answer']?.toString();
        confidence = (resp['confidence'] as num?)?.toDouble();
        passages = (resp['passages'] as List? ?? []).toList();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Answer failed: $e')));
    } finally {
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('StudyMate')),
      body: Row(
        children: [
          // Left: Ask area
          Expanded(
            flex: 6,
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: questionCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Ask a question about your PDFs',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    ElevatedButton.icon(
                      onPressed: busy ? null : () => _ask(focus: false),
                      icon: const Icon(Icons.question_answer),
                      label: const Text('Answer'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: busy ? null : () => _ask(focus: true),
                      icon: const Icon(Icons.pageview),
                      label: const Text('Ask This Page'),
                    ),
                    if (busy) ...[
                      const SizedBox(width: 16),
                      const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    ]
                  ]),
                  const Divider(height: 24),
                  if (answerText != null) ...[
                    const Text('Answer', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    SelectableText(answerText!),
                    const SizedBox(height: 6),
                    if (confidence != null)
                      LinearProgressIndicator(value: (confidence!).clamp(0, 1.0), minHeight: 8),
                    const SizedBox(height: 6),
                    const Text('Sources', style: TextStyle(fontWeight: FontWeight.bold)),
                    ...passages.map((p) => Text('- ${p['meta']['file']} p.${p['meta']['page']}  (score=${(p['score'] as num?)?.toStringAsFixed(2) ?? '0.0'})')),
                  ]
                ],
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          // Right: Settings + PDF preview
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: SingleChildScrollView(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: serverCtrl,
                    decoration: const InputDecoration(labelText: 'Server URL', hintText: 'http://<host>:8000', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  Row(children: [
                    const Text('Backend:'),
                    const SizedBox(width: 8),
                    DropdownButton<String>(
                      value: backend,
                      items: const [
                        DropdownMenuItem(value: 'granite', child: Text('granite (HF)')),
                        DropdownMenuItem(value: 'watsonx', child: Text('watsonx')),
                      ],
                      onChanged: (v) => setState(() => backend = v ?? 'granite'),
                    ),
                    const SizedBox(width: 24),
                    const Text('Top-K:'),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 160,
                      child: Slider(
                        value: topK.toDouble(),
                        min: 3,
                        max: 12,
                        divisions: 9,
                        label: '$topK',
                        onChanged: (v) => setState(() => topK = v.round()),
                      ),
                    ),
                  ]),
                  const Divider(height: 24),
                  Row(children: [
                    ElevatedButton.icon(onPressed: busy ? null : _upload, icon: const Icon(Icons.upload_file), label: const Text('Add to Library')),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(onPressed: busy ? null : _ingest, icon: const Icon(Icons.playlist_add_check), label: const Text('Ingest PDFs')),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(onPressed: busy ? null : _refresh, icon: const Icon(Icons.refresh), label: const Text('Refresh')),
                  ]),
                  const SizedBox(height: 12),
                  if (pdfs.isEmpty)
                    const Text('No PDFs found. Upload files then run Ingest.')
                  else ...[
                    Row(children: [
                      const Text('Preview PDF:'),
                      const SizedBox(width: 8),
                      DropdownButton<String>(
                        value: selectedPdf,
                        items: pdfs.map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                        onChanged: (v) => setState(() {
                          selectedPdf = v;
                          selectedPage = 1;
                          _loadPageText();
                        }),
                      ),
                      const SizedBox(width: 16),
                      const Text('Page:'),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 80,
                        child: TextFormField(
                          initialValue: '$selectedPage',
                          keyboardType: TextInputType.number,
                          onFieldSubmitted: (v) {
                            final n = int.tryParse(v) ?? 1;
                            setState(() => selectedPage = n);
                            _loadPageText();
                          },
                          decoration: const InputDecoration(border: OutlineInputBorder()),
                        ),
                      )
                    ]),
                    const SizedBox(height: 8),
                    Text('Page text (preview):', style: Theme.of(context).textTheme.titleSmall),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(6)),
                      constraints: const BoxConstraints(minHeight: 120, maxHeight: 300),
                      child: SingleChildScrollView(child: Text(pageText)),
                    )
                  ]
                ]),
              ),
            ),
          )
        ],
      ),
    );
  }
}

