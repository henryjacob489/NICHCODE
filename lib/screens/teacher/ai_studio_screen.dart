import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:http/http.dart' as http;
import 'package:markdown/markdown.dart' as markdown;
import '../../core/studio_background.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../providers/app_state.dart';

class AIStudioScreen extends StatefulWidget {
  const AIStudioScreen({super.key});
  @override
  State<AIStudioScreen> createState() => _AIStudioScreenState();
}

class _AIStudioScreenState extends State<AIStudioScreen> {
  MaterialKind kind = MaterialKind.lessonNote;
  String? _subject;
  String? _className;
  String term = 'First Term';
  final topicController = TextEditingController();
  bool generating = false;
  String? _error;

  @override
  void dispose() {
    topicController.dispose();
    super.dispose();
  }

  List<String> get _subjectOptions => appState.assignedSubjects.isNotEmpty
      ? appState.assignedSubjects
      : const ['Mathematics'];

  List<String> _classOptionsFor(String subject) {
    final mine = appState.myAssignments
        .where((a) => a['name'] == subject)
        .map((a) => a['class'] as String)
        .toSet()
        .toList();
    return mine.isNotEmpty ? mine : appState.availableClasses;
  }

  String get _currentSubject {
    final options = _subjectOptions;
    final chosen = _subject;
    return chosen != null && options.contains(chosen) ? chosen : options.first;
  }

  String get _currentClass {
    final options = _classOptionsFor(_currentSubject);
    final chosen = _className;
    return chosen != null && options.contains(chosen) ? chosen : options.first;
  }

  Future<void> generate() async {
    final topic = topicController.text.trim();
    if (topic.isEmpty) return;
    final subject = _currentSubject;
    final className = _currentClass;

    setState(() {
      generating = true;
      _error = null;
    });

    try {
      final result = await AIService.generateMaterial(
        subject: subject,
        className: className,
        term: term,
        topic: topic,
        kind: kind,
      );

      if (!mounted) return;
      setState(() => generating = false);

      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PreviewScreen(material: result),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        generating = false;
        _error = e.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Generation failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = _subjectOptions;
    final classes = _classOptionsFor(_currentSubject);

    return StudioBackground(
      child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF536BE6), Color(0xFF8B5CF6)],
                ),
              ),
              child: const Icon(Icons.auto_awesome, color: Colors.white, size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('AI Studio', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, color: ink)),
                  Text('Create notes, quizzes and more for your classes', style: TextStyle(fontSize: 12, color: muted)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: MaterialKind.values
              .map((k) => ChoiceChip(
                    label: Text(kindLabel(k)),
                    selected: kind == k,
                    onSelected: (_) => setState(() => kind = k),
                    selectedColor: const Color(0xFFE8EBFF),
                    labelStyle: TextStyle(
                        fontWeight: FontWeight.w700, color: kind == k ? primary : muted),
                  ))
              .toList(),
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<String>(
          key: ValueKey('subject-$_currentSubject'),
          initialValue: _currentSubject,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Subject'),
          items: subjects.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
          onChanged: (v) => setState(() {
            _subject = v ?? _currentSubject;
            _className = null;
          }),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey('class-$_currentSubject-$_currentClass'),
              initialValue: _currentClass,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Class'),
              items: classes.map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
              onChanged: (v) => setState(() => _className = v ?? _currentClass),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey('term-$term'),
              initialValue: term,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Term'),
              items: const ['First Term', 'Second Term', 'Third Term']
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: (v) => setState(() => term = v ?? term),
            ),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: topicController,
          decoration: const InputDecoration(
              labelText: 'Topic or sub-topic', hintText: 'e.g. Construction of angles'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
        ],
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: generating ? null : generate,
          icon: generating
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.auto_awesome),
          label: Text(generating ? 'Generating...' : 'Generate teaching resource'),
        ),
      ],
    ),
    );
  }
}

class PreviewScreen extends StatelessWidget {
  const PreviewScreen({super.key, required this.material});
  final TeachingMaterial material;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Review draft')),
      body: StudioBackground(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildContentCard(context),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                appState.addMaterial(material);
                Navigator.pop(context);
              },
              icon: const Icon(Icons.bookmark_add_rounded),
              label: const Text('Save to Library'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildContentCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Main markdown content
            MarkdownBody(
              data: material.content,
              styleSheet: MarkdownStyleSheet(
                p: const TextStyle(height: 1.65, fontSize: 15),
                h1: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: ink),
                h2: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: ink),
                h3: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: ink),
                code: const TextStyle(fontFamily: 'monospace', fontSize: 13, color: Colors.deepOrange),
                codeblockDecoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(8),
                ),
                blockquote: const TextStyle(color: muted, fontStyle: FontStyle.italic),
                listBullet: const TextStyle(fontSize: 15, height: 1.65),
              ),
              extensionSet: markdown.ExtensionSet.gitHubFlavored,
              onTapLink: (text, href, title) {
                if (href != null) {
                  // Handle internal media references like media://<id>
                  if (href.startsWith('media://')) {
                    final id = href.substring('media://'.length);
                    _showMediaDialog(context, id);
                  }
                }
              },
            ),
            // Media gallery at the bottom
            if (material.media.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Text('Attached Media', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ...material.media.map((m) => _buildMediaItem(context, m)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMediaItem(BuildContext context, MaterialMedia media) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(_iconForType(media.type), color: primary, size: 20),
                const SizedBox(width: 8),
                Text(
                  _labelForType(media.type),
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                const Spacer(),
                if (media.caption != null)
                  Flexible(
                    child: Text(
                      media.caption!,
                      style: const TextStyle(fontSize: 12, color: muted),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _renderMediaContent(context, media),
            if (media.altText != null) ...[
              const SizedBox(height: 8),
              Text(media.altText!, style: const TextStyle(fontSize: 12, color: muted, fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _renderMediaContent(BuildContext context, MaterialMedia media) {
    switch (media.type) {
      case MediaType.image:
        return _buildImage(media);
      case MediaType.diagram:
        return _buildDiagram(media);
      case MediaType.chart:
        return _buildChart(media);
      case MediaType.latex:
        return _buildLatex(media);
    }
  }

  Widget _buildImage(MaterialMedia media) {
    // Support base64 data URIs, HTTP URLs, and local assets
    if (media.url.startsWith('data:')) {
      // Base64 encoded image
      final base64Str = media.url.split(',').last;
      final bytes = base64Decode(base64Str);
      return Image.memory(bytes, fit: BoxFit.contain, errorBuilder: _imageError);
    } else if (media.url.startsWith('http')) {
      return Image.network(media.url, fit: BoxFit.contain, errorBuilder: _imageError);
    } else {
      return Image.asset(media.url, fit: BoxFit.contain, errorBuilder: _imageError);
    }
  }

  Widget _buildDiagram(MaterialMedia media) {
    // Support Mermaid diagrams via metadata
    final mermaid = media.metadata?['mermaid'] as String?;
    if (mermaid != null && mermaid.isNotEmpty) {
      // For now, render as code block with copy button
      // In production, you'd use a Mermaid renderer widget
      return SelectableText(mermaid, style: const TextStyle(fontFamily: 'monospace', fontSize: 12));
    }
    // Fallback: treat as image
    return _buildImage(media);
  }

  Widget _buildChart(MaterialMedia media) {
    // Chart data in metadata: { "type": "bar", "data": {...} }
    // For now, show placeholder
    final chartType = media.metadata?['type'] as String? ?? 'chart';
    return Container(
      height: 200,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.bar_chart, size: 48, color: muted),
          const SizedBox(height: 8),
          Text('$chartType chart', style: const TextStyle(color: muted)),
          if (media.metadata != null) ...[
            const SizedBox(height: 4),
            Text('Data: ${media.metadata!.keys.join(', ')}', style: const TextStyle(fontSize: 11, color: muted)),
          ],
        ],
      ),
    );
  }

  Widget _buildLatex(MaterialMedia media) {
    final latex = media.metadata?['latex'] as String? ?? media.url;
    if (latex.isEmpty) return const SizedBox.shrink();
    // Render inline LaTeX as math text - simple wrapper approach
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4F8),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFC5C5F0), width: 1),
      ),
      child: SelectableText(
        latex,
        style: const TextStyle(
          fontFamily: 'Georgia',
          fontStyle: FontStyle.italic,
          fontSize: 15,
          color: Color(0xFF333366),
          height: 1.4,
        ),
      ),
    );
  }

  Widget _imageError(BuildContext context, Object error, StackTrace? stackTrace) {
    return Container(
      height: 150,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF5F5F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image, size: 48, color: muted),
          SizedBox(height: 8),
          Text('Failed to load image', style: TextStyle(color: muted)),
        ],
      ),
    );
  }

  void _showMediaDialog(BuildContext context, String mediaId) {
    final media = material.media.firstWhere((m) => m.id == mediaId, orElse: () => material.media.first);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_labelForType(media.type), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              _renderMediaContent(context, media),
              if (media.caption != null) ...[
                const SizedBox(height: 12),
                Text(media.caption!, style: const TextStyle(color: muted)),
              ],
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        ),
      ),
    );
  }

  IconData _iconForType(MediaType type) {
    switch (type) {
      case MediaType.image:
        return Icons.image;
      case MediaType.diagram:
        return Icons.account_tree;
      case MediaType.chart:
        return Icons.bar_chart;
      case MediaType.latex:
        return Icons.functions;
    }
  }

  String _labelForType(MediaType type) {
    switch (type) {
      case MediaType.image:
        return 'Image';
      case MediaType.diagram:
        return 'Diagram';
      case MediaType.chart:
        return 'Chart';
      case MediaType.latex:
        return 'Formula';
    }
  }
}

/// Service for communicating with the AI backend
class AIService {
  /// Default AI backend URL - can be overridden at runtime via [AIService.baseUrl]
  /// For Android emulator, use 'http://10.0.2.2:8000/api' to reach host machine
  /// For physical device, use the server's LAN IP address
  static String baseUrl = 'https://nichtech.com.ng/api';
  static const Duration _timeout = Duration(seconds: 150);

  /// Generate teaching material via server-side AI
  static Future<TeachingMaterial> generateMaterial({
    required String subject,
    required String className,
    required String term,
    required String topic,
    required MaterialKind kind,
  }) async {
    final uri = Uri.parse('${AIService.baseUrl}/ai/generate');

    final request = {
      'subject': subject,
      'class': className,
      'term': term,
      'topic': topic,
      'kind': kind.name, // lessonNote, lessonPlan, examQuestions
    };

    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(request),
    ).timeout(_timeout);

    if (response.statusCode != 200) {
      throw Exception('Server error: ${response.statusCode} - ${response.body}');
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;

    // Parse media array
    final mediaList = <MaterialMedia>[];
    if (data['media'] is List) {
      for (final item in data['media'] as List) {
        mediaList.add(MaterialMedia(
          id: item['id']?.toString() ?? UniqueKey().toString(),
          type: MediaType.values.firstWhere(
            (e) => e.name == (item['type'] as String? ?? 'image'),
            orElse: () => MediaType.image,
          ),
          url: item['url']?.toString() ?? '',
          altText: item['altText']?.toString(),
          caption: item['caption']?.toString(),
          metadata: item['metadata'] as Map<String, dynamic>?,
        ));
      }
    }

    return TeachingMaterial(
      title: data['title']?.toString() ?? '$subject • $topic',
      subject: subject,
      className: className,
      topic: topic,
      kind: kind,
      content: data['content']?.toString() ?? '',
      media: mediaList,
    );
  }
}