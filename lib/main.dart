import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

const bg = Color(0xFF100B20), panel = Color(0xFF211536), pink = Color(0xFFFF65B8), purple = Color(0xFFB58AFF);
const games = ['Memory', 'XO', 'Hangman', 'Mastermind', 'Connect 4'];

// Replace these with the Cloudinary cloud name and unsigned upload preset.
const cloudinaryCloudName = 'wqwqo4ro';
const cloudinaryUploadPreset = 'iivf10lz';
// Set this to the Worker URL after deploying backend/worker.
const workerBaseUrl = 'https://YOUR-WORKER-NAME.YOUR-SUBDOMAIN.workers.dev';

Future<List<String>> uploadMemoryImages(List<XFile> files) async {
  if (cloudinaryCloudName == 'YOUR_CLOUD_NAME' || cloudinaryUploadPreset == 'YOUR_UNSIGNED_UPLOAD_PRESET') {
    throw Exception('Cloudinary setup is not finished yet.');
  }
  final urls = <String>[];
  for (final file in files) {
    final request = http.MultipartRequest('POST', Uri.parse('https://api.cloudinary.com/v1_1/$cloudinaryCloudName/image/upload'));
    request.fields['upload_preset'] = cloudinaryUploadPreset;
    request.files.add(await http.MultipartFile.fromPath('file', file.path));
    final streamed = await request.send();
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Image upload failed (' + response.statusCode.toString() + ').');
    }
    final result = jsonDecode(response.body) as Map<String, dynamic>;
    final url = result['secure_url'];
    if (url is! String || !url.startsWith('https://res.cloudinary.com/')) {
      throw Exception('Cloudinary returned an invalid image URL.');
    }
    urls.add(url);
  }
  return urls;
}

Future<Map<String, dynamic>> callApi(String method, String path, [Map<String, dynamic>? data]) async {
  if (workerBaseUrl.contains('YOUR-WORKER-NAME')) {
    throw Exception('The game server URL has not been connected yet.');
  }
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw Exception('Sign in first.');
  final token = await user.getIdToken();
  final uri = Uri.parse('$workerBaseUrl$path');
  final response = method == 'GET'
      ? await http.get(uri, headers: {'Authorization': 'Bearer $token'})
      : await http.post(uri, headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        }, body: jsonEncode(data ?? {}));
  final decoded = jsonDecode(response.body) as Map<String, dynamic>;
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception(decoded['error'] ?? 'Game server request failed.');
  }
  return decoded;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await FirebaseAuth.instance.signInAnonymously();
  runApp(const YangApp());
}

class YangApp extends StatelessWidget {
  const YangApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Yang',
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme.fromSeed(seedColor: pink, brightness: Brightness.dark),
    ),
    home: const HomeScreen(),
  );
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> create(BuildContext context, String game) async {
    try {
      List<String> imageUrls = [];
      if (game == 'Memory') {
        final picked = await ImagePicker().pickMultiImage(imageQuality: 85);
        if (picked.length < 2 || picked.length > 12) {
          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Choose between 2 and 12 images for Memory.')),
          );
          return;
        }
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Uploading ${picked.length} images...')),
        );
        imageUrls = await uploadMemoryImages(picked);
      }
      final result = await callApi('POST', '/rooms', {
        'game': game,
        if (game == 'Memory') 'imageUrls': imageUrls,
      });
      final code = result['code'] as String;
      if (context.mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(code: code)));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> join(BuildContext context, String code) async {
    try {
      final normalized = code.trim().toUpperCase();
      await callApi('POST', '/rooms/$normalized/join');
      if (context.mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(code: normalized)));
      }
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const SizedBox(height: 24),
          const Center(child: Text('Yang 💞', style: TextStyle(fontSize: 40, fontWeight: FontWeight.w900, color: pink))),
          const Center(child: Text('Play together, anywhere', style: TextStyle(color: Colors.white70))),
          const SizedBox(height: 28),
          const Text('Choose a game', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          for (final game in games)
            Card(
              color: panel,
              child: ListTile(
                title: Text(game, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text(game == 'Memory' ? 'Online • 2 players • Upload your photos' : 'Online • 2 players'),
                trailing: const Icon(Icons.chevron_right, color: pink),
                onTap: () => create(context, game),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () {
              final controller = TextEditingController();
              showDialog(
                context: context,
                builder: (_) => AlertDialog(
                  backgroundColor: panel,
                  title: const Text('Join room'),
                  content: TextField(
                    controller: controller,
                    maxLength: 6,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(hintText: 'ROOM CODE'),
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                    FilledButton(
                      onPressed: () {
                        final code = controller.text;
                        Navigator.pop(context);
                        join(context, code);
                      },
                      child: const Text('Join'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.group_add),
            label: const Text('Join with room code'),
          ),
        ],
      ),
    ),
  );
}

class RoomScreen extends StatefulWidget {
  final String code;
  const RoomScreen({super.key, required this.code});

  @override
  State<RoomScreen> createState() => _RoomScreenState();
}

class _RoomScreenState extends State<RoomScreen> {
  Map<String, dynamic>? room;
  String? error;
  Timer? poller;
  bool loading = true;
  bool refreshing = false;

  @override
  void initState() {
    super.initState();
    refresh();
    poller = Timer.periodic(const Duration(seconds: 1), (_) => refresh());
  }

  @override
  void dispose() {
    poller?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (refreshing) return;
    refreshing = true;
    try {
      final result = await callApi('GET', '/rooms/${widget.code}');
      if (!mounted) return;
      setState(() {
        room = Map<String, dynamic>.from(result['room'] as Map);
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    } finally {
      refreshing = false;
    }
  }

  Future<void> move(String action, dynamic value) async {
    try {
      await callApi('POST', '/rooms/${widget.code}/move', {'action': action, 'value': value});
      await refresh();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = room;
    return Scaffold(
      appBar: AppBar(title: Text('Room ${widget.code}'), backgroundColor: bg),
      body: loading && current == null
          ? const Center(child: CircularProgressIndicator())
          : error != null && current == null
              ? Center(child: Text('Room error: $error'))
              : current == null
                  ? const Center(child: Text('Room closed'))
                  : _buildRoom(current),
    );
  }

  Widget _buildRoom(Map<String, dynamic> data) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final players = Map<String, dynamic>.from(data['players'] as Map);
    final state = Map<String, dynamic>.from(data['publicState'] as Map);
    final turn = data['turn'] as String;
    if (players.length < 2) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Waiting for player 2...'),
            const SizedBox(height: 10),
            const Text('Share this code'),
            SelectableText(widget.code, style: const TextStyle(fontSize: 34, color: pink, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }
    final isPlayerOne = players[uid] == 'Player 1';
    final otherPlayer = players.keys.firstWhere((player) => player != uid);
    final finished = (state['winner'] ?? '') != '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            finished ? 'Game finished: ${state['winner']}' : turn == uid ? 'Your turn' : 'Opponent turn',
            style: const TextStyle(color: pink, fontSize: 18),
          ),
        ),
        if (data['game'] == 'Memory')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Pairs: ${(state['scores'] as Map?)?[uid] ?? 0} • Opponent: ${(state['scores'] as Map?)?[otherPlayer] ?? 0}'),
          ),
        Expanded(
          child: GameBoard(
            game: data['game'] as String,
            state: state,
            mark: isPlayerOne ? 'X' : 'O',
            enabled: turn == uid && !finished && data['status'] == 'playing',
            onMove: move,
          ),
        ),
        if (data['status'] == 'waiting') const Text('Waiting for opponent'),
      ],
    );
  }
}

class GameBoard extends StatelessWidget {
  final String game;
  final Map<String, dynamic> state;
  final String mark;
  final bool enabled;
  final void Function(String action, dynamic value) onMove;

  const GameBoard({
    super.key,
    required this.game,
    required this.state,
    required this.mark,
    required this.enabled,
    required this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    if (game == 'XO') {
      final board = List<String>.from(state['board'] as List);
      return GridView.builder(
        padding: const EdgeInsets.all(22),
        itemCount: 9,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8,
        ),
        itemBuilder: (_, i) => InkWell(
          onTap: !enabled || board[i].isNotEmpty ? null : () => onMove('place', i),
          child: Container(
            decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(14)),
            child: Center(child: Text(board[i], style: const TextStyle(fontSize: 48, color: pink))),
          ),
        ),
      );
    }
    if (game == 'Connect 4') {
      final board = List<String>.from(state['board'] as List);
      return GridView.builder(
        padding: const EdgeInsets.all(10),
        itemCount: 42,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7, crossAxisSpacing: 4, mainAxisSpacing: 4,
        ),
        itemBuilder: (_, i) => InkWell(
          onTap: !enabled ? null : () => onMove('drop', i % 7),
          child: Container(
            decoration: const BoxDecoration(color: panel, shape: BoxShape.circle),
            child: Center(
              child: Text(board[i].isEmpty ? '' : board[i], style: const TextStyle(color: pink, fontSize: 23, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      );
    }
    if (game == 'Memory') {
      final open = List<int>.from(state['open'] as List);
      final matched = List<int>.from(state['matched'] as List);
      final revealed = Map<String, dynamic>.from(state['revealed'] as Map);
      final imageUrls = List<String>.from(state['imageUrls'] as List);
      return GridView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: imageUrls.length * 2,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3, crossAxisSpacing: 8, mainAxisSpacing: 8,
        ),
        itemBuilder: (_, i) {
          final visible = matched.contains(i) || open.contains(i);
          final imageIndex = revealed['$i'] as int?;
          return InkWell(
            onTap: !enabled || matched.contains(i) || open.contains(i) ? null : () => onMove('flip', i),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(12)),
              child: visible && imageIndex != null
                ? Image.network(imageUrls[imageIndex], fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, color: pink)))
                : const Center(child: Icon(Icons.question_mark, color: purple, size: 32)),
            ),
          );
        },
      );
    }
    if (game == 'Hangman') {
      final guessed = List<String>.from(state['guessed'] as List);
      final masked = state['masked'] as String;
      return ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Text(masked.split('').join(' '), textAlign: TextAlign.center, style: const TextStyle(fontSize: 28, letterSpacing: 4)),
          const SizedBox(height: 10),
          Text('Wrong guesses: ${state['wrong']}/6', textAlign: TextAlign.center),
          if ((state['winner'] ?? '') != '') Text('Word: ${state['answer']}', textAlign: TextAlign.center, style: const TextStyle(color: pink, fontSize: 20)),
          const SizedBox(height: 25),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('').map((letter) => SizedBox(
              width: 42,
              child: FilledButton(
                onPressed: !enabled || guessed.contains(letter) ? null : () => onMove('letter', letter),
                child: Text(letter),
              ),
            )).toList(),
          ),
        ],
      );
    }
    return _MastermindBoard(
      enabled: enabled,
      guesses: List<Map<String, dynamic>>.from((state['guesses'] as List).map((item) => Map<String, dynamic>.from(item as Map))),
      answer: state['answer'] as String?,
      winner: state['winner'] as String? ?? '',
      onGuess: (value) => onMove('guess', value),
    );
  }
}

class _MastermindBoard extends StatefulWidget {
  final bool enabled;
  final List<Map<String, dynamic>> guesses;
  final String? answer;
  final String winner;
  final ValueChanged<String> onGuess;
  const _MastermindBoard({required this.enabled, required this.guesses, required this.answer, required this.winner, required this.onGuess});

  @override
  State<_MastermindBoard> createState() => _MastermindBoardState();
}

class _MastermindBoardState extends State<_MastermindBoard> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      const Text('Guess the 4-digit code using digits 0–5.'),
      TextField(
        controller: controller,
        enabled: widget.enabled,
        maxLength: 4,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(hintText: 'Example: 1250'),
        onSubmitted: (value) => submit(value),
      ),
      FilledButton(
        onPressed: !widget.enabled ? null : () => submit(controller.text),
        child: const Text('Submit guess'),
      ),
      if (widget.winner.isNotEmpty)
        Text('Result: ${widget.winner} • Secret code: ${widget.answer ?? 'Hidden'}', style: const TextStyle(color: pink, fontSize: 20)),
      for (final guess in widget.guesses.reversed)
        ListTile(
          title: Text(guess['value'].toString()),
          subtitle: Text('Exact: ${guess['exact']} • Misplaced: ${guess['misplaced']}'),
        ),
    ],
  );

  void submit(String value) {
    if (!RegExp(r'^[0-5]{4}$').hasMatch(value)) return;
    widget.onGuess(value);
    controller.clear();
  }
}
