import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

class StudyMateApi {
  String baseUrl;
  StudyMateApi({required this.baseUrl});

  Uri _u(String path, [Map<String, dynamic>? q]) => Uri.parse(baseUrl + path).replace(queryParameters: q?.map((k, v) => MapEntry(k, '$v')));

  Future<Map<String, dynamic>> health() async {
    final r = await http.get(_u('/health'));
    if (r.statusCode != 200) throw Exception('Health failed ${r.statusCode}');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<List<String>> listPdfs() async {
    final r = await http.get(_u('/pdfs'));
    if (r.statusCode != 200) throw Exception('List PDFs failed');
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    final list = (m['pdfs'] as List).map((e) => e.toString()).toList();
    return list;
  }

  Future<void> uploadPdfs(List<File> files) async {
    final req = http.MultipartRequest('POST', _u('/upload'));
    for (final f in files) {
      final stream = http.ByteStream(f.openRead());
      final length = await f.length();
      req.files.add(http.MultipartFile('files', stream, length, filename: f.path.split(Platform.pathSeparator).last));
    }
    final resp = await req.send();
    if (resp.statusCode != 200) {
      throw Exception('Upload failed ${resp.statusCode}');
    }
  }

  Future<Map<String, dynamic>> ingest() async {
    final r = await http.post(_u('/ingest'));
    if (r.statusCode != 200) throw Exception('Ingest failed');
    return jsonDecode(r.body) as Map<String, dynamic>;
  }

  Future<String> getPageText(String file, int page) async {
    final r = await http.get(_u('/pdfs/$file/page/$page/text'));
    if (r.statusCode != 200) throw Exception('Page text failed');
    final m = jsonDecode(r.body) as Map<String, dynamic>;
    return (m['text'] as String?) ?? '';
  }

  Future<Map<String, dynamic>> answer({
    required String question,
    String backend = 'granite',
    int topK = 6,
    String? focusFile,
    int? focusPage,
  }) async {
    final body = {
      'question': question,
      'backend': backend,
      'top_k': topK,
      if (focusFile != null && focusPage != null) 'focus': {'file': focusFile, 'page': focusPage}
    };
    final r = await http.post(
      _u('/answer'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(body),
    );
    if (r.statusCode != 200) {
      throw Exception('Answer failed: ${r.statusCode} ${r.body}');
    }
    return jsonDecode(r.body) as Map<String, dynamic>;
  }
}

