import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';

const bg = Color(0xFF100B20), panel = Color(0xFF211536), pink = Color(0xFFFF65B8), purple = Color(0xFFB58AFF);
const games = ['Memory', 'XO', 'Hangman', 'Mastermind', 'Connect 4', 'Ludo', 'Battleship', 'ارسم وخمّن'];

// Replace these with the Cloudinary cloud name and unsigned upload preset.
const cloudinaryCloudName = 'wqwqo4ro';
const cloudinaryUploadPreset = 'iivf10lz';
// Set this to the Worker URL after deploying backend/worker.
const workerBaseUrl = 'https://yang.panzer-20000027.workers.dev';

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



Future<void> uploadMusicBytes(Uint8List bytes, String filename, String title, String mimetype) async {
  if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
    throw Exception('The audio file must be smaller than 20 MB.');
  }
  final policy = await callApi('POST', '/music/policy');
  final key = Uri.encodeQueryComponent(policy['apiKey'] as String);
  final signedPolicy = Uri.encodeQueryComponent(policy['policy'] as String);
  final signature = Uri.encodeQueryComponent(policy['signature'] as String);
  final uploadUri = Uri.parse('https://www.filestackapi.com/api/store/S3?key=$key&policy=$signedPolicy&signature=$signature');
  final response = await http.post(uploadUri, headers: {'Content-Type': mimetype}, body: bytes);
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw Exception('Filestack upload failed (${response.statusCode}).');
  }
  final uploaded = jsonDecode(response.body) as Map<String, dynamic>;
  final handle = uploaded['handle']?.toString();
  if (handle == null || handle.isEmpty) throw Exception('Filestack did not return a file handle.');
  await callApi('POST', '/music', {
    'handle': handle,
    'title': title.trim().isEmpty ? filename : title.trim(),
    'filename': filename,
    'mimetype': uploaded['mimetype'] ?? mimetype,
    'size': uploaded['size'] ?? bytes.length,
  });
}

final music = AudioPlayer();
late SharedPreferences prefs;
String playerName = '';
double volume = 0.35;
int trackIndex = 0;
bool muted = false;
final playlist = <String>["music/song_01.mp3","music/song_02.mp3","music/song_03.mp3","music/song_04.mp3","music/song_05.mp3","music/song_06.mp3"];
const trackTitles = <String>['القصة واللي كان','Always Remember Us This Way','عايزاني أقول إيه','Until I Found You','حقك عليا','ولا عاش ولا كان'];
Future<void> playTrack(int index) async {
  trackIndex = index % playlist.length;
  try { await music.play(AssetSource(playlist[trackIndex]), volume: muted ? 0 : volume); } catch (_) {}
}
Future<void> initPreferences() async {
  prefs = await SharedPreferences.getInstance();
  playerName = prefs.getString('playerName') ?? '';
  volume = prefs.getDouble('volume') ?? 0.35;
  muted = prefs.getBool('muted') ?? false;
  trackIndex = (prefs.getInt('trackIndex') ?? 0) % playlist.length;
  music.onPlayerComplete.listen((_) { playTrack((trackIndex + 1) % playlist.length); });
  await playTrack(trackIndex);
}
Future<void> showSettings(BuildContext context, {bool first = false}) async {
  final controller = TextEditingController(text: playerName);
  await showDialog<void>(context: context, barrierDismissible: !first,
    builder: (dialogContext) => StatefulBuilder(builder: (context, setLocal) =>
      PopScope(canPop: !first || playerName.isNotEmpty, child: AlertDialog(
        backgroundColor: panel,
        title: Text(first ? 'Choose your name' : 'Settings'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: controller, maxLength: 20, decoration: const InputDecoration(labelText: 'Your name')),
          if (!first) ...[
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Mute music'), value: muted,
              onChanged: (v) { setLocal(() => muted = v); prefs.setBool('muted', v); music.setVolume(v ? 0 : volume); }),
            Slider(value: volume, onChanged: (v) { setLocal(() => volume = v); prefs.setDouble('volume', v); music.setVolume(muted ? 0 : v); }),
            DropdownButton<int>(isExpanded: true, value: trackIndex,
              items: [for (int i = 0; i < playlist.length; i++) DropdownMenuItem(value: i, child: Text(trackTitles[i], overflow: TextOverflow.ellipsis))],
              onChanged: (v) { if (v != null) { playTrack(v); prefs.setInt('trackIndex', v); setLocal(() {}); } }),
          ],
        ])),
        actions: [FilledButton(onPressed: () async {
          if (controller.text.trim().isEmpty) return;
          playerName = controller.text.trim();
          await prefs.setString('playerName', playerName);
          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
        }, child: const Text('Save'))],
      )),
    ));
  controller.dispose();
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await FirebaseAuth.instance.signInAnonymously();
  await initPreferences();
  runApp(const YangApp());
}

class YangApp extends StatelessWidget {
  const YangApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Yang',
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: Colors.transparent,
      appBarTheme: const AppBarTheme(backgroundColor: bg, elevation: 0, centerTitle: true),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14))),
      colorScheme: ColorScheme.fromSeed(seedColor: pink, brightness: Brightness.dark),
    ),
    builder: (context, child) => Stack(fit: StackFit.expand, children: [
      Image.asset('assets/images/VEGA_1798222876760.jpg', fit: BoxFit.cover),
      const ColoredBox(color: Color(0xD9100B20)),
      child ?? const SizedBox.shrink(),
    ]),
    home: const HomeScreen(),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}
class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    if (playerName.isEmpty) WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showSettings(context, first: true);
    });
  }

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
        'name': playerName,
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
      await callApi('POST', '/rooms/$normalized/join', {'name': playerName});
      if (context.mounted) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => RoomScreen(code: normalized)));
      }
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  void showJoin(BuildContext context) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Join a room'),
        content: TextField(
          controller: controller,
          maxLength: 6,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'Enter room code', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            final code = controller.text.trim();
            if (code.isEmpty) return;
            Navigator.pop(dialogContext);
            join(context, code);
          }, child: const Text('Join')),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: DecoratedBox(
      decoration: const BoxDecoration(gradient: LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Colors.transparent, Colors.transparent, Colors.transparent],
      )),
      child: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
              sliver: SliverToBoxAdapter(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(alignment: Alignment.centerRight, child: IconButton(onPressed: () => showSettings(context), icon: const Icon(Icons.tune_rounded))),
                  const Text('Yang 💞', style: TextStyle(fontSize: 42, fontWeight: FontWeight.w900, letterSpacing: -2, color: Colors.white)),
                  const Text('Play together, anywhere', style: TextStyle(color: Colors.white70, fontSize: 16)),
                  const SizedBox(height: 24),
                  SizedBox(width: double.infinity, child: FilledButton.icon(
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)), backgroundColor: const Color(0xFFB83F9B)),
                    onPressed: () => showJoin(context),
                    icon: const Icon(Icons.login_rounded), label: const Text('Join with room code'),
                  )),
                  const SizedBox(height: 12),
                  SizedBox(width: double.infinity, child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14), side: const BorderSide(color: pink)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MusicScreen())),
                    icon: const Icon(Icons.library_music_rounded), label: const Text('Music library'),
                  )),
                  const SizedBox(height: 28),
                  const Text('Choose a game', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  const Text('Tap a game to create a room', style: TextStyle(color: Colors.white60)),
                ],
              )),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.83,
                ),
                delegate: SliverChildBuilderDelegate((context, i) {
                  final game = games[i];
                  final colors = gameColors[i];
                  return GameTile(game: game, colors: colors, icon: gameIcons[i], onTap: () => create(context, game));
                }, childCount: games.length),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const gameColors = <List<Color>>[
  [Color(0xFFAB3C9C), Color(0xFF50226F)],
  [Color(0xFF5D55D7), Color(0xFF27286E)],
  [Color(0xFF148A82), Color(0xFF164B64)],
  [Color(0xFFB45A34), Color(0xFF77345F)],
  [Color(0xFF277ABF), Color(0xFF333D8A)],
  [Color(0xFF2E9B76), Color(0xFF185B57)],
  [Color(0xFF2878A8), Color(0xFF243D72)],
  [Color(0xFFB33F86), Color(0xFF56318D)],
];
const gameIcons = [Icons.style_rounded, Icons.close_rounded, Icons.text_fields_rounded, Icons.palette_rounded, Icons.grid_view_rounded, Icons.casino_rounded, Icons.directions_boat_rounded, Icons.brush_rounded];

class GameTile extends StatefulWidget {
  final String game;
  final List<Color> colors;
  final IconData icon;
  final VoidCallback onTap;
  const GameTile({super.key, required this.game, required this.colors, required this.icon, required this.onTap});
  @override
  State<GameTile> createState() => _GameTileState();
}

class _GameTileState extends State<GameTile> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: pressed ? 0.96 : 1,
    duration: const Duration(milliseconds: 140),
    child: Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onHighlightChanged: (v) => setState(() => pressed = v),
        onTap: widget.onTap,
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: widget.colors),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: Colors.white24),
          ),
          child: Stack(children: [
            Positioned(right: -18, top: -20, child: Container(width: 100, height: 100, decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white12))),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Center(child: Hero(
                  tag: 'game-${widget.game}',
                  child: GameIllustration(game: widget.game),
                ))),
                Text(widget.game, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19)),
                const SizedBox(height: 4),
                const Text('2 players  •  Online', style: TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}


class MusicScreen extends StatefulWidget {
  const MusicScreen({super.key});
  @override
  State<MusicScreen> createState() => _MusicScreenState();
}
class _MusicScreenState extends State<MusicScreen> {
  List<Map<String, dynamic>> tracks = [];
  bool loading = true;
  bool busy = false;
  int? playingId;

  @override
  void initState() {
    super.initState();
    loadTracks();
  }

  Future<void> loadTracks() async {
    try {
      final result = await callApi('GET', '/music');
      if (!mounted) return;
      setState(() {
        tracks = (result['tracks'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> addSong() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.audio, withData: true);
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not read this audio file.')));
      return;
    }
    setState(() => busy = true);
    try {
      await uploadMusicBytes(bytes, file.name, file.name.replaceAll(RegExp(r'\.[^.]+$'), ''), file.extension == 'mp3' ? 'audio/mpeg' : 'audio/' + (file.extension ?? 'mpeg'));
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
      if (action != 'stroke') await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = room;
    return Scaffold(
      appBar: AppBar(title: Text('Room ${widget.code}'), backgroundColor: Colors.transparent),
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
            const Text('Waiting for your opponent...'),
            const SizedBox(height: 10),
            const Text('Share this code'),
            SelectableText(widget.code, style: const TextStyle(fontSize: 34, color: pink, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }
    final isPlayerOne = players[uid] == 'Player 1';
    final names = Map<String, dynamic>.from((state['names'] as Map?) ?? {});
    final otherPlayer = players.keys.firstWhere((player) => player != uid);
    final finished = (state['winner'] ?? '') != '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            finished ? 'Winner: ${names[players.entries.where((e) => e.value == state['winner']).map((e) => e.key).firstOrNull] ?? state['winner']}' : state['phase'] == 'setup' ? 'Choose your secret' : turn == uid ? 'Your turn' : 'Opponent turn',
            style: const TextStyle(color: pink, fontSize: 18),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Row(children: [
          Expanded(child: Text(names[uid]?.toString() ?? 'You', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: pink, fontWeight: FontWeight.bold))),
          const Icon(Icons.sports_esports_rounded, color: Colors.white54),
          Expanded(child: Text(names[otherPlayer]?.toString() ?? 'Opponent', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: purple, fontWeight: FontWeight.bold))),
        ])),
        if (data['game'] == 'ارسم وخمّن') Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('النقاط: ${(state['scores'] as Map?)?[uid] ?? 0}  •  الخصم: ${(state['scores'] as Map?)?[otherPlayer] ?? 0}')),
        if (data['game'] == 'Memory')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Pairs: ${(state['scores'] as Map?)?[uid] ?? 0} • Opponent: ${(state['scores'] as Map?)?[otherPlayer] ?? 0}'),
          ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xF02C2041), Color(0xF0161027)]),
              borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white24),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: GameBoard(
            game: data['game'] as String,
            state: state,
            mark: isPlayerOne ? 'X' : 'O',
            enabled: !finished && data['status'] == 'playing' && (data['game'] == 'ارسم وخمّن' ? (state['phase'] == 'choose' ? state['isDrawer'] == true : (state['phase'] == 'draw' && (state['isDrawer'] == true || turn != uid))) : (state['phase'] == 'setup' ? state['myChoice'] != true : turn == uid)),
            onMove: move,
          ),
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
  final Future<void> Function(String action, dynamic value) onMove;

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
    if (game == 'ارسم وخمّن') return DrawingBoard(state: state, enabled: enabled, onMove: onMove);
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
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF382450), panel]),
              borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
            child: Center(child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
              child: Text(board[i], key: ValueKey(board[i]), style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: board[i] == 'X' ? pink : purple)),
            )),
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
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: board[i].isEmpty ? const Color(0xFF100B20) : board[i] == 'X' ? pink : purple,
              border: Border.all(color: Colors.white24, width: 2),
              boxShadow: board[i].isEmpty ? [] : [BoxShadow(color: (board[i] == 'X' ? pink : purple).withOpacity(0.4), blurRadius: 8)],
            ),
            child: const SizedBox.shrink(),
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
          crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10,
        ),
        itemBuilder: (_, i) {
          final visible = matched.contains(i) || open.contains(i);
          final imageIndex = revealed['$i'] as int?;
          return InkWell(
            onTap: !enabled || matched.contains(i) || open.contains(i) ? null : () => onMove('flip', i),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white24)),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
                child: visible && imageIndex != null
                  ? Image.network(imageUrls[imageIndex], key: ValueKey('face-$i'), fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, color: pink)))
                  : Container(key: ValueKey('back-$i'), decoration: const BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7040A5), Color(0xFF34204F)])),
                      child: const Center(child: Icon(Icons.auto_awesome_rounded, color: purple, size: 32))),
              ),
            ),
          );
        },
      );
    }
    if (game == 'Ludo') return LudoBoard(state: state, enabled: enabled, onMove: onMove, playerOne: mark == 'X');
    if (game == 'Battleship') {
      if (state['phase'] == 'setup') {
        if (state['myReady'] == true) return const Center(child: Text('تم تأكيد أسطولك، في انتظار اللاعب الآخر...', textAlign: TextAlign.center));
        return BattleshipSetup(enabled: enabled, onConfirm: (ships) => onMove('fleet', ships));
      }
      final shots = List<Map<String,dynamic>>.from((state['myShots'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
      return Column(children: [
        const Padding(padding: EdgeInsets.all(12), child: Text('Find all enemy ships', style: TextStyle(fontSize: 20,fontWeight: FontWeight.bold))),
        Expanded(child: GridView.builder(padding: const EdgeInsets.all(12),itemCount:64,gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:8,crossAxisSpacing:4,mainAxisSpacing:4),itemBuilder: (_,i) {
          final shot=shots.where((x)=>x['i']==i).firstOrNull;
          return InkWell(onTap: enabled && shot==null ? ()=>onMove('shot',i) : null, child: Container(decoration: BoxDecoration(color: shot==null?const Color(0xFF244B70):shot['hit']==true?pink:const Color(0xFF52677A),borderRadius: BorderRadius.circular(7),border: Border.all(color:Colors.white24)),child: Center(child: Icon(shot==null?Icons.water_drop_rounded:shot['hit']==true?Icons.close_rounded:Icons.circle_outlined,color:Colors.white,size:18))));
        })), const Padding(padding: EdgeInsets.only(bottom:12), child: Text('Pink = hit  •  Grey = miss', style: TextStyle(color:Colors.white70))),
      ]);
    }
    if (game == 'Hangman') {
      if (state['phase'] == 'setup') {
        return SecretWordBoard(enabled: enabled, onSubmit: (word) => onMove('secret', word));
      }
      final guessed = List<String>.from(state['guessed'] as List);
      final masked = state['masked'] as String;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Guess their word', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            for (final ch in masked.split(''))
              Container(width: 42, height: 56, alignment: Alignment.center,
                decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: purple)),
                child: Text(ch == '_' ? '·' : ch, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 18),
          Text('Wrong letters: ${state['wrong']}', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Wrap(spacing: 6, runSpacing: 8, alignment: WrapAlignment.center,
            children: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('').map((letter) => SizedBox(
              width: 43, height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, backgroundColor: panel),
                onPressed: !enabled || guessed.contains(letter) ? null : () => onMove('letter', letter),
                child: Text(letter),
              ),
            )).toList()),
          if ((state['winner'] ?? '') != '') Text('Result: ${state['winner']} • ${state['answer']}', style: const TextStyle(color: pink)),
        ],
      );
    }
    return _MastermindBoard(
      enabled: enabled,
      setup: state['phase'] == 'setup',
      guesses: List<Map<String, dynamic>>.from((state['guesses'] as List).map((item) => Map<String, dynamic>.from(item as Map))),
      answer: state['answer'] as String?,
      winner: state['winner'] as String? ?? '',
      onGuess: (value) => onMove(state['phase'] == 'setup' ? 'secret' : 'guess', value),
    );
  }
}



class BattleshipSetup extends StatefulWidget {
  final bool enabled;
  final ValueChanged<List<List<int>>> onConfirm;
  const BattleshipSetup({super.key,required this.enabled,required this.onConfirm});
  @override State<BattleshipSetup> createState()=>_BattleshipSetupState();
}
class _BattleshipSetupState extends State<BattleshipSetup>{
  final lengths=[5,4,3,2,2];
  final ships=<List<int>>[];
  int selected=0;
  bool horizontal=true;
  List<int> preview=[];
  void tapCell(int cell){
    if(!widget.enabled||selected>=5)return;
    final nextSelected=preview.isNotEmpty?selected+1:selected;
    if(nextSelected>=5)return;
    final row=cell~/8,col=cell%8,len=lengths[nextSelected];
    final cells=List<int>.generate(len,(i)=>horizontal?row*8+col+i:(row+i)*8+col);
    if((horizontal&&col+len>8)||(!horizontal&&row+len>8))return;
    final used=ships.expand((x)=>x).toSet();
    if(preview.isNotEmpty)used.addAll(preview);
    if(cells.any(used.contains))return;
    setState((){
      if(preview.isNotEmpty){ships.add(preview);selected=nextSelected;}
      preview=cells;
    });
  }
  void reset(){setState((){ships.clear();preview=[];selected=0;});}
  @override Widget build(BuildContext context){
    final used=ships.expand((x)=>x).toSet(),current=preview.toSet();
    final ready=selected==4&&preview.isNotEmpty;
    return Column(children:[
      const SizedBox(height:8),
      const Text('وزّع سفنك بنفسك',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
      Text(selected<5?'السفينة رقم ${selected+1} • الطول ${lengths[selected]}':'الأسطول جاهز',style:const TextStyle(color:Colors.white70)),
      const SizedBox(height:8),
      Wrap(spacing:8,children:[
        OutlinedButton.icon(onPressed:widget.enabled?()=>setState(()=>horizontal=!horizontal):null,icon:const Icon(Icons.screen_rotation),label:Text(horizontal?'أفقي':'رأسي')),
        OutlinedButton.icon(onPressed:widget.enabled&&preview.isNotEmpty?()=>setState(()=>preview=[]):null,icon:const Icon(Icons.undo),label:const Text('إلغاء الاختيار')),
        OutlinedButton(onPressed:widget.enabled?reset:null,child:const Text('إعادة التوزيع')),
      ]),
      Expanded(child:Center(child:AspectRatio(aspectRatio:1,child:GridView.builder(
        padding:const EdgeInsets.all(10),itemCount:64,
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:8,crossAxisSpacing:3,mainAxisSpacing:3),
        itemBuilder:(context,i){
          final isCurrent=current.contains(i),isUsed=used.contains(i);
          return InkWell(onTap:widget.enabled&&selected<5?()=>tapCell(i):null,
            child:Container(decoration:BoxDecoration(color:isCurrent?pink:isUsed?purple:const Color(0xFF244B70),borderRadius:BorderRadius.circular(6),border:Border.all(color:Colors.white24)),
              child:(isCurrent||isUsed)?const Icon(Icons.directions_boat,color:Colors.white,size:17):null));
        })))),
      Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(
        onPressed:widget.enabled&&ready?()=>widget.onConfirm([...ships,preview]):null,
        icon:const Icon(Icons.check_circle),label:const Text('تأكيد الأسطول'))),
    ]);
  }
}


class LudoBoard extends StatelessWidget {
  final Map<String,dynamic> state;
  final bool enabled,playerOne;
  final Future<void> Function(String,dynamic) onMove;
  const LudoBoard({super.key,required this.state,required this.enabled,required this.onMove,required this.playerOne});
  static const track=<List<int>>[
    [6,1],[6,2],[6,3],[6,4],[6,5],[5,6],[4,6],[3,6],[2,6],[1,6],[0,6],[0,7],[0,8],
    [1,8],[2,8],[3,8],[4,8],[5,8],[6,9],[6,10],[6,11],[6,12],[6,13],[6,14],[7,14],[8,14],
    [8,13],[8,12],[8,11],[8,10],[8,9],[9,8],[10,8],[11,8],[12,8],[13,8],[14,8],[14,7],[14,6],
    [13,6],[12,6],[11,6],[10,6],[9,6],[8,5],[8,4],[8,3],[8,2],[8,1],[8,0],[7,0],[6,0]
  ];
  static const safe={0,8,13,21,26,34,39,47};
  static const homesOne=[[2,2],[2,4],[4,2],[4,4]];
  static const homesTwo=[[10,10],[10,12],[12,10],[12,12]];
  static const laneOne=[[7,1],[7,2],[7,3],[7,4],[7,5],[7,7]];
  static const laneTwo=[[7,13],[7,12],[7,11],[7,10],[7,9],[7,7]];
  @override Widget build(BuildContext context){
    final mine=List<int>.from(state['myTokens'] as List? ?? [-1,-1,-1,-1]);
    final theirs=List<int>.from(state['opponentTokens'] as List? ?? [-1,-1,-1,-1]);
    final dice=state['dice'] as int? ?? 0;
    final start=playerOne?0:26,enemyStart=playerOne?26:0;
    final mineHome=playerOne?homesOne:homesTwo,enemyHome=playerOne?homesTwo:homesOne;
    final mineLane=playerOne?laneOne:laneTwo,enemyLane=playerOne?laneTwo:laneOne;
    final mineColor=playerOne?pink:purple,enemyColor=playerOne?purple:pink;
    bool canMove(int p)=>p==-1?dice==6:p<57&&p+dice<=57;
    final ownAt=<String,List<int>>{},enemyAt=<String,List<int>>{};
    String key(List<int> cell)=>'${cell[0]},${cell[1]}';
    for(var i=0;i<4;i++){
      final p=mine[i];
      final cell=p==-1?mineHome[i]:p<52?track[(start+p)%52]:mineLane[p-52];
      (ownAt[key(cell)]??=[]).add(i);
      final q=theirs[i];
      final enemyCell=q==-1?enemyHome[i]:q<52?track[(enemyStart+q)%52]:enemyLane[q-52];
      (enemyAt[key(enemyCell)]??=[]).add(i);
    }
    final trackKeys=track.map(key).toSet();
    final laneOneKeys=laneOne.map(key).toSet(),laneTwoKeys=laneTwo.map(key).toSet();
    return Column(children:[
      Padding(padding:const EdgeInsets.all(7),child:Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
        Text('أنت • ${mine.where((p)=>p==57).length}/4',style:TextStyle(color:mineColor,fontWeight:FontWeight.bold)),
        Container(width:54,height:54,alignment:Alignment.center,decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),child:Text(dice==0?'🎲':'$dice',style:const TextStyle(color:bg,fontSize:28,fontWeight:FontWeight.bold))),
        Text('الخصم • ${theirs.where((p)=>p==57).length}/4',style:TextStyle(color:enemyColor,fontWeight:FontWeight.bold)),
      ])),
      Expanded(child:Center(child:AspectRatio(aspectRatio:1,child:GridView.builder(
        physics:const NeverScrollableScrollPhysics(),padding:const EdgeInsets.all(3),itemCount:225,
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:15),
        itemBuilder:(context,index){
          final r=index~/15,c=index%15,k='$r,$c';
          final onTrack=trackKeys.contains(k),isOneLane=laneOneKeys.contains(k),isTwoLane=laneTwoKeys.contains(k);
          final inOneBase=r>=1&&r<=5&&c>=1&&c<=5,inTwoBase=r>=9&&r<=13&&c>=9&&c<=13;
          final isCenter=r>=6&&r<=8&&c>=6&&c<=8;
          Color color=Colors.transparent;
          if(onTrack)color=safe.contains(track.indexWhere((cell)=>cell[0]==r&&cell[1]==c))?const Color(0xFFFFD166):panel;
          if(isOneLane)color=pink.withOpacity(.45);
          if(isTwoLane)color=purple.withOpacity(.45);
          if(inOneBase)color=pink.withOpacity(.13);
          if(inTwoBase)color=purple.withOpacity(.13);
          if(isCenter)color=const Color(0xFF4A365E);
          final own=ownAt[k]??[],enemy=enemyAt[k]??[];
          final tokenWidgets=<Widget>[];
          for(final _ in own)tokenWidgets.add(Container(width:12,height:12,decoration:BoxDecoration(color:mineColor,shape:BoxShape.circle,border:const Border.fromBorderSide(BorderSide(color:Colors.white,width:1)))));
          for(final _ in enemy)tokenWidgets.add(Container(width:12,height:12,decoration:BoxDecoration(color:enemyColor,shape:BoxShape.circle,border:const Border.fromBorderSide(BorderSide(color:Colors.white,width:1)))));
          final ownToken=own.isNotEmpty?own.first:null;
          return InkWell(
            onTap:enabled&&dice>0&&ownToken!=null&&canMove(mine[ownToken])?()=>onMove('token',ownToken):null,
            child:Container(margin:const EdgeInsets.all(.35),decoration:BoxDecoration(color:color,border:Border.all(color:onTrack||isOneLane||isTwoLane?Colors.white24:Colors.transparent,width:.4)),
              child:tokenWidgets.isEmpty?((isCenter&&r==7&&c==7)?const Center(child:Icon(Icons.star,color:Colors.amber,size:18)):null):Center(child:Wrap(spacing:0,runSpacing:0,children:tokenWidgets.take(4).toList()))));
        },
      )))),
      Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Wrap(spacing:5,children:[for(var i=0;i<4;i++)ActionChip(
        backgroundColor:mine[i]==57?Colors.green:panel,
        label:Text('قطعة ${i+1} • ${mine[i]==-1?'البيت':mine[i]==57?'وصلت':mine[i]+1}',style:const TextStyle(color:Colors.white,fontSize:11)),
        onPressed:enabled&&dice>0&&canMove(mine[i])?()=>onMove('token',i):null)])),
      Padding(padding:const EdgeInsets.all(6),child:FilledButton.icon(onPressed:enabled&&dice==0?()=>onMove('roll',true):null,icon:const Icon(Icons.casino),label:const Text('ارمِ النرد'))),
      const Text('6 لإخراج القطعة • الخانات الذهبية آمنة • أكل قطعة الخصم يعيدها للبيت',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70,fontSize:11)),
    ]);
  }
}

class DrawingBoard extends StatefulWidget {
  final Map<String, dynamic> state;
  final bool enabled;
  final Future<void> Function(String, dynamic) onMove;
  const DrawingBoard({super.key, required this.state, required this.enabled, required this.onMove});
  @override
  State<DrawingBoard> createState() => _DrawingBoardState();
}
class _DrawingBoardState extends State<DrawingBoard> {
  final guess = TextEditingController();
  Timer? _clock;
  Timer? _strokeFlushTimer;
  List<Map<String,dynamic>> live = [];
  int _sentPointCount = 0;
  String color = 'white';
  Future<void> _sendQueue = Future<void>.value();
  static const colors = {'white':Colors.white,'pink':pink,'purple':purple,'yellow':Colors.yellow,'blue':Colors.lightBlue,'green':Colors.lightGreen};
  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }
  @override
  void dispose(){_clock?.cancel();_strokeFlushTimer?.cancel();guess.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) {
    final drawer = widget.state['isDrawer'] == true;
    final phase = widget.state['phase'];
    final strokes = List<List<dynamic>>.from((widget.state['strokes'] as List? ?? []).map((s)=>List<dynamic>.from(s as List)));
    final deadline = (widget.state['deadline'] as num?)?.toInt() ?? 0;
    final remaining = deadline > 0 ? ((deadline - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 60) : 0;
    final lastGuess = widget.state['lastGuess'] as Map?;
    final showWrong = lastGuess != null && lastGuess['correct'] == false &&
        DateTime.now().millisecondsSinceEpoch - ((lastGuess['at'] as num?)?.toInt() ?? 0) < 4000;
    if (phase == 'finished') {
      return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.emoji_events_rounded,size:72,color:Colors.amber),
        const SizedBox(height:12),
        const Text('انتهت اللعبة!',style:TextStyle(fontSize:28,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        const Text('أول لاعب وصل إلى ٥ نقاط هو الفائز',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70,fontSize:17)),
      ]));
    }
    if (phase == 'choose' && drawer) {
      final options=List<String>.from(widget.state['myOptions'] as List? ?? []);
      return Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.lightbulb_rounded,size:60,color:Colors.yellow),
        const Text('اختار كلمة ترسمها',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
        if ((widget.state['lastRoundResult'] ?? '').toString().isNotEmpty) Padding(padding:const EdgeInsets.only(bottom:12),child:Text(widget.state['lastRoundResult'].toString(),style:const TextStyle(color:Colors.amber,fontSize:17,fontWeight:FontWeight.bold))),
        const SizedBox(height:18),
        for(final word in options) Padding(padding:const EdgeInsets.only(bottom:10),child:SizedBox(width:double.infinity,child:FilledButton(onPressed:widget.enabled?()=>widget.onMove('choose',word):null,child:Text(word,style:const TextStyle(fontSize:19))))),
      ])));
    }
    if (phase == 'choose') return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      if ((widget.state['lastRoundResult'] ?? '').toString().isNotEmpty) Text(widget.state['lastRoundResult'].toString(),style:const TextStyle(color:Colors.amber,fontSize:18,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),const Text('مستني الرسام يختار كلمة...')
    ]));
    return Column(children:[
      Padding(padding:const EdgeInsets.all(10),child:Column(children:[
        Text(drawer?'ارسم الكلمة: ${widget.state['myWord']??''}':'خمن الرسمة!',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const SizedBox(height:5),
        Text('الوقت المتبقي: $remaining ثانية',style:TextStyle(color:remaining<=10?Colors.orangeAccent:Colors.white70,fontWeight:FontWeight.bold)),
        if(showWrong) const Text('إجابة غلط، حاول تاني',style:TextStyle(color:Colors.orangeAccent,fontWeight:FontWeight.bold)),
      ])),
      Expanded(child:LayoutBuilder(builder:(context,box){
        final size=Size(box.maxWidth,box.maxHeight);
        return GestureDetector(
          onPanStart:drawer&&widget.enabled?(d){
            final p=d.localPosition;
            _strokeFlushTimer?.cancel();
            _sentPointCount=0;
            setState(()=>live=[{'x':(p.dx/size.width).clamp(0.0,1.0),'y':(p.dy/size.height).clamp(0.0,1.0),'c':color,'w':4}]);
            _strokeFlushTimer=Timer.periodic(const Duration(milliseconds:250),(_)=>_flushStrokeChunk());
          }:null,
          onPanUpdate:drawer&&widget.enabled?(d){
            final p=d.localPosition;
            setState(()=>live=[...live,{'x':(p.dx/size.width).clamp(0.0,1.0),'y':(p.dy/size.height).clamp(0.0,1.0),'c':color,'w':4}]);
          }:null,
          onPanEnd:drawer&&widget.enabled?(_)=>_finishStroke():null,
          onPanCancel:drawer&&widget.enabled?_finishStroke:null,
          child:Container(
            color:const Color(0xFF171126),
            width:double.infinity,
            child:CustomPaint(size:size,painter:_DrawingPainter(strokes,live),child:const SizedBox.expand()),
          ),
        );
      })),
      if(drawer) Padding(padding:const EdgeInsets.all(8),child:Row(children:[
        for(final entry in colors.entries) IconButton(onPressed:()=>setState(()=>color=entry.key),icon:Icon(Icons.circle,color:entry.value)),
        IconButton(onPressed:widget.enabled?_queueClear:null,icon:const Icon(Icons.delete_outline)),
      ])) else Padding(padding:const EdgeInsets.all(10),child:Row(children:[
        Expanded(child:TextField(controller:guess,decoration:const InputDecoration(hintText:'اكتب تخمينك',border:OutlineInputBorder()),onSubmitted:(_)=>_sendGuess())),
        const SizedBox(width:8),FilledButton(onPressed:widget.enabled?_sendGuess:null,child:const Text('خمن')),
      ])),
    ]);
  }
  void _flushStrokeChunk(){
    if(live.isEmpty || _sentPointCount>=live.length)return;
    var start=_sentPointCount==0?0:_sentPointCount-1;
    while(start<live.length){
      final end=(start+120).clamp(0,live.length);
      final chunk=List<Map<String,dynamic>>.from(live.sublist(start,end));
      if(chunk.isEmpty)break;
      _queueStroke(chunk);
      _sentPointCount=end;
      if(end>=live.length)break;
      start=end-1;
    }
  }
  Future<void> _finishStroke() async {
    _strokeFlushTimer?.cancel();
    _strokeFlushTimer=null;
    _flushStrokeChunk();
    await _sendQueue;
    if(mounted)setState(()=>live=[]);
    _sentPointCount=0;
  }
  void _queueStroke(List<Map<String,dynamic>> points){
    if(points.isEmpty)return;
    final chunk=List<Map<String,dynamic>>.from(points);
    _sendQueue=_sendQueue.then((_)=>widget.onMove('stroke',chunk));
  }
  void _queueClear(){
    _sendQueue=_sendQueue.then((_)=>widget.onMove('clear',true));
  }
  void _sendGuess(){final value=guess.text.trim();if(value.isNotEmpty){widget.onMove('guess',value);guess.clear();}}
}
class _DrawingPainter extends CustomPainter {
  final List<List<dynamic>> strokes;
  final List<Map<String,dynamic>> live;
  _DrawingPainter(this.strokes,this.live);
  static const palette={'pink':pink,'purple':purple,'white':Colors.white,'yellow':Colors.yellow,'blue':Colors.lightBlue,'green':Colors.lightGreen};
  @override
  void paint(Canvas canvas,Size size){
    for(final stroke in [...strokes,if(live.isNotEmpty)live]) {
      final points=stroke.map((p)=>Map<String,dynamic>.from(p as Map)).toList();
      if(points.isEmpty)continue;
      final paint=Paint();
      paint.color=palette[points.first['c']] ?? Colors.white;
      paint.strokeWidth=(points.first['w'] as num).toDouble();
      paint.strokeCap=StrokeCap.round;
      paint.style=PaintingStyle.stroke;
      if(points.length==1){final p=points.first;canvas.drawCircle(Offset((p['x'] as num)*size.width,(p['y'] as num)*size.height),paint.strokeWidth/2,paint..style=PaintingStyle.fill);}
      else {final path=Path()..moveTo((points.first['x'] as num)*size.width,(points.first['y'] as num)*size.height);for(final p in points.skip(1)){path.lineTo((p['x'] as num)*size.width,(p['y'] as num)*size.height);}canvas.drawPath(path,paint);}
    }
  }
  @override bool shouldRepaint(covariant _DrawingPainter old)=>true;
}

class _MastermindBoard extends StatefulWidget {
  final bool enabled;
  final bool setup;
  final List<Map<String, dynamic>> guesses;
  final String? answer;
  final String winner;
  final ValueChanged<String> onGuess;
  const _MastermindBoard({required this.enabled, required this.setup, required this.guesses, required this.answer, required this.winner, required this.onGuess});

  @override
  State<_MastermindBoard> createState() => _MastermindBoardState();
}

class _MastermindBoardState extends State<_MastermindBoard> {
  static const palette = [
    Color(0xFFFF547D), Color(0xFFFFCB4D), Color(0xFF48D6A0),
    Color(0xFF53A8FF), Color(0xFFB47CFF), Color(0xFFFF934F),
  ];
  String selected = '';
  void choose(int i) {
    if (!widget.enabled || selected.length >= 4) return;
    setState(() => selected += i.toString());
  }
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(widget.setup ? 'Choose your secret colors' : 'Build your color guess', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      Text(widget.setup ? 'Your opponent will try to guess these.' : 'Pick four colors, then submit your guess.', style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 20),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: List.generate(4, (i) =>
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 48, height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < selected.length ? palette[int.parse(selected[i])] : panel,
            border: Border.all(color: Colors.white24, width: 2),
          ),
        ),
      )),
      const SizedBox(height: 20),
      Wrap(
        alignment: WrapAlignment.center, spacing: 12, runSpacing: 12,
        children: List.generate(palette.length, (i) => InkWell(
          onTap: widget.enabled && selected.length < 4 ? () => choose(i) : null,
          customBorder: const CircleBorder(),
          child: Container(width: 46, height: 46, decoration: BoxDecoration(
            shape: BoxShape.circle, color: palette[i],
            border: Border.all(color: Colors.white38, width: 2),
          )),
        )),
      ),
      const SizedBox(height: 18),
      Row(children: [
        TextButton.icon(onPressed: widget.enabled && selected.isNotEmpty ? () => setState(() => selected = selected.substring(0, selected.length - 1)) : null,
          icon: const Icon(Icons.backspace_outlined), label: const Text('Undo')),
        const Spacer(),
        FilledButton(onPressed: widget.enabled && selected.length == 4 ? () {
          widget.onGuess(selected);
          setState(() => selected = '');
        } : null, child: Text(widget.setup ? 'Lock secret' : 'Submit guess')),
      ]),
      if (widget.winner.isNotEmpty) Text('Result: ${widget.winner}', style: const TextStyle(color: pink, fontSize: 20)),
      const SizedBox(height: 18),
      for (final guess in widget.guesses.reversed)
        Card(
          color: panel,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, children: guess['value'].toString().split('').where((v) => int.tryParse(v) != null && int.parse(v) < palette.length).map((v) =>
                CircleAvatar(radius: 13, backgroundColor: palette[int.parse(v)]),
              ).toList()),
              const SizedBox(height: 8),
              Text('Exact: ${guess['exact']}  •  Misplaced: ${guess['misplaced']}', style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
    ],
  );
}

class SecretWordBoard extends StatefulWidget {
  final bool enabled;
  final ValueChanged<String> onSubmit;
  const SecretWordBoard({super.key, required this.enabled, required this.onSubmit});
  @override
  State<SecretWordBoard> createState() => _SecretWordBoardState();
}
class _SecretWordBoardState extends State<SecretWordBoard> {
  final controller = TextEditingController();
  @override
  void dispose() { controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(Icons.lock_outline_rounded, size: 64, color: pink),
      const SizedBox(height: 18),
      const Text('Choose your secret word', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const Text('Enter 5 English letters. Your opponent will guess them.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 20),
      TextField(controller: controller, enabled: widget.enabled, obscureText: true, maxLength: 5,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(hintText: '5-letter word', border: OutlineInputBorder()),
        onChanged: (_) => setState(() {})),
      FilledButton(onPressed: widget.enabled && RegExp(r'^[A-Za-z]{5}$').hasMatch(controller.text.trim())
        ? () => widget.onSubmit(controller.text.trim().toUpperCase()) : null,
        child: const Text('Lock secret')),
    ],
  );
}

class GameIllustration extends StatelessWidget {
  final String game;
  const GameIllustration({super.key, required this.game});
  Widget tile(Widget child, Color color, {double size = 42}) => Container(
    width: size, height: size, alignment: Alignment.center,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.white38),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))]),
    child: child,
  );
  @override
  Widget build(BuildContext context) {
    if (game == 'Memory') {
      return SizedBox(width: 92, height: 82, child: Stack(alignment: Alignment.center, children: [
        Transform.translate(offset: const Offset(-15, 0), child: Transform.rotate(angle: -0.22, child: tile(const Icon(Icons.auto_awesome, color: Colors.white, size: 30), const Color(0xFF8F61E5), size: 58))),
        Transform.translate(offset: const Offset(15, 3), child: Transform.rotate(angle: 0.18, child: tile(const Icon(Icons.favorite_rounded, color: Colors.white, size: 30), const Color(0xFFFF72AE), size: 58))),
      ]));
    }
    if (game == 'XO') {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Transform.rotate(angle: -0.12, child: tile(const Text('X', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)), const Color(0xFF8C76FF))),
        const SizedBox(width: 4),
        Transform.rotate(angle: 0.12, child: tile(const Text('O', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)), const Color(0xFFFF77B4))),
      ]);
    }
    if (game == 'Hangman') {
      return Transform.rotate(angle: -0.08, child: tile(const Text('A ?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)), const Color(0xFF38BAA5), size: 74));
    }
    if (game == 'Ludo') {
      return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.casino_rounded,size:68,color:Colors.white)));
    }
    if (game == 'Battleship') {
      return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.directions_boat_filled_rounded,size:68,color:Colors.white)));
    }
    if (game == 'ارسم وخمّن') return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.brush_rounded,size:68,color:Colors.white)));
    if (game == 'Mastermind') {
      const colors = [
        Color(0xFFFFCE56),
        Color(0xFFFF729F),
        Color(0xFF66D8EF),
        Color(0xFFB398FF),
      ];
      return SizedBox(
        width: 86,
        height: 78,
        child: GridView.count(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          crossAxisCount: 2,
          mainAxisSpacing: 7,
          crossAxisSpacing: 7,
          children: colors.map<Widget>((c) {
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  colors: [Colors.white, c, c],
                ),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
            );
          }).toList(),
        ),
      );
    }
    return SizedBox(width: 90, height: 76, child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xFF648BFF), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white38)),
      child: GridView.count(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, crossAxisCount: 4, mainAxisSpacing: 4, crossAxisSpacing: 4,
        children: List.generate(12, (i) => DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: i == 5 || i == 10 ? const Color(0xFFFFD15C) : i == 8 || i == 9 ? pink : bg))),
      ),
    ));
  }
}
), ''), file.extension == 'mp3' ? 'audio/mpeg' : 'audio/${file.extension ?? 'mpeg'}');
      await loadTracks();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Song uploaded for everyone.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> importBundledSongs() async {
    setState(() => busy = true);
    int added = 0;
    try {
      for (int i = 0; i < playlist.length; i++) {
        final filename = 'song_${(i + 1).toString().padLeft(2, '0')}.mp3';
        final data = await rootBundle.load('assets/music/$filename');
        await uploadMusicBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), filename, trackTitles[i], 'audio/mpeg');
        added++;
      }
      await loadTracks();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Uploaded $added built-in songs.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported $added songs. ${e.toString()}')));
      await loadTracks();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> playSong(Map<String, dynamic> track) async {
    try {
      await music.play(UrlSource(track['url'] as String), volume: muted ? 0 : volume);
      if (mounted) setState(() => playingId = track['id'] as int);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not play this song: $e')));
    }
  }

  Future<void> deleteSong(Map<String, dynamic> track) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: panel,
      title: const Text('Delete song?'),
      content: Text('Delete "${track['title']}" for everyone?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
      ],
    ));
    if (yes != true) return;
    setState(() => busy = true);
    try {
      await callApi('POST', '/music/${track['id']}/delete');
      if (playingId == track['id']) { await music.stop(); playingId = null; }
      await loadTracks();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Music library')),
    body: SafeArea(child: Column(children: [
      Padding(padding: const EdgeInsets.all(16), child: Column(children: [
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: busy ? null : addSong,
          icon: const Icon(Icons.upload_file_rounded),
          label: const Text('Upload a song'),
        )),
        const SizedBox(height: 8),
        SizedBox(width: double.infinity, child: OutlinedButton.icon(
          onPressed: busy ? null : importBundledSongs,
          icon: const Icon(Icons.library_music_rounded),
          label: const Text('Upload the 6 songs included with Yang'),
        )),
        const SizedBox(height: 6),
        const Text('MP3, M4A, AAC, WAV, OGG or FLAC • Max 20 MB per file', style: TextStyle(color: Colors.white60, fontSize: 12)),
      ])),
      if (busy) const LinearProgressIndicator(),
      Expanded(child: loading
        ? const Center(child: CircularProgressIndicator())
        : tracks.isEmpty
          ? const Center(child: Text('No songs yet. Upload the first one.'))
          : RefreshIndicator(onRefresh: loadTracks, child: ListView.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) {
                final track = tracks[index];
                final isPlaying = playingId == track['id'];
                return ListTile(
                  leading: IconButton(icon: Icon(isPlaying ? Icons.pause_circle_filled : Icons.play_circle_fill, color: pink, size: 34),
                    onPressed: () async { if (isPlaying) { await music.pause(); setState(() => playingId = null); } else { await playSong(track); } }),
                  title: Text(track['title']?.toString() ?? 'Untitled', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${((track['size'] as num?)?.toInt() ?? 0) ~/ 1024} KB'),
                  trailing: IconButton(icon: const Icon(Icons.delete_outline, color: Colors.white70),
                    onPressed: busy ? null : () => deleteSong(track)),
                );
              },
            )),
      ),
    ])),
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
      if (action != 'stroke') await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = room;
    return Scaffold(
      appBar: AppBar(title: Text('Room ${widget.code}'), backgroundColor: Colors.transparent),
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
            const Text('Waiting for your opponent...'),
            const SizedBox(height: 10),
            const Text('Share this code'),
            SelectableText(widget.code, style: const TextStyle(fontSize: 34, color: pink, fontWeight: FontWeight.bold)),
          ],
        ),
      );
    }
    final isPlayerOne = players[uid] == 'Player 1';
    final names = Map<String, dynamic>.from((state['names'] as Map?) ?? {});
    final otherPlayer = players.keys.firstWhere((player) => player != uid);
    final finished = (state['winner'] ?? '') != '';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            finished ? 'Winner: ${names[players.entries.where((e) => e.value == state['winner']).map((e) => e.key).firstOrNull] ?? state['winner']}' : state['phase'] == 'setup' ? 'Choose your secret' : turn == uid ? 'Your turn' : 'Opponent turn',
            style: const TextStyle(color: pink, fontSize: 18),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6), child: Row(children: [
          Expanded(child: Text(names[uid]?.toString() ?? 'You', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: pink, fontWeight: FontWeight.bold))),
          const Icon(Icons.sports_esports_rounded, color: Colors.white54),
          Expanded(child: Text(names[otherPlayer]?.toString() ?? 'Opponent', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(color: purple, fontWeight: FontWeight.bold))),
        ])),
        if (data['game'] == 'ارسم وخمّن') Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('النقاط: ${(state['scores'] as Map?)?[uid] ?? 0}  •  الخصم: ${(state['scores'] as Map?)?[otherPlayer] ?? 0}')),
        if (data['game'] == 'Memory')
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Pairs: ${(state['scores'] as Map?)?[uid] ?? 0} • Opponent: ${(state['scores'] as Map?)?[otherPlayer] ?? 0}'),
          ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xF02C2041), Color(0xF0161027)]),
              borderRadius: BorderRadius.circular(28), border: Border.all(color: Colors.white24),
              boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: GameBoard(
            game: data['game'] as String,
            state: state,
            mark: isPlayerOne ? 'X' : 'O',
            enabled: !finished && data['status'] == 'playing' && (data['game'] == 'ارسم وخمّن' ? (state['phase'] == 'choose' ? state['isDrawer'] == true : (state['phase'] == 'draw' && (state['isDrawer'] == true || turn != uid))) : (state['phase'] == 'setup' ? state['myChoice'] != true : turn == uid)),
            onMove: move,
          ),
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
  final Future<void> Function(String action, dynamic value) onMove;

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
    if (game == 'ارسم وخمّن') return DrawingBoard(state: state, enabled: enabled, onMove: onMove);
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
            decoration: BoxDecoration(
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF382450), panel]),
              borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
            child: Center(child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
              child: Text(board[i], key: ValueKey(board[i]), style: TextStyle(fontSize: 48, fontWeight: FontWeight.w800, color: board[i] == 'X' ? pink : purple)),
            )),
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
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: board[i].isEmpty ? const Color(0xFF100B20) : board[i] == 'X' ? pink : purple,
              border: Border.all(color: Colors.white24, width: 2),
              boxShadow: board[i].isEmpty ? [] : [BoxShadow(color: (board[i] == 'X' ? pink : purple).withOpacity(0.4), blurRadius: 8)],
            ),
            child: const SizedBox.shrink(),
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
          crossAxisCount: 3, crossAxisSpacing: 10, mainAxisSpacing: 10,
        ),
        itemBuilder: (_, i) {
          final visible = matched.contains(i) || open.contains(i);
          final imageIndex = revealed['$i'] as int?;
          return InkWell(
            onTap: !enabled || matched.contains(i) || open.contains(i) ? null : () => onMove('flip', i),
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(18), border: Border.all(color: Colors.white24)),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                transitionBuilder: (child, animation) => ScaleTransition(scale: animation, child: child),
                child: visible && imageIndex != null
                  ? Image.network(imageUrls[imageIndex], key: ValueKey('face-$i'), fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, color: pink)))
                  : Container(key: ValueKey('back-$i'), decoration: const BoxDecoration(
                      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7040A5), Color(0xFF34204F)])),
                      child: const Center(child: Icon(Icons.auto_awesome_rounded, color: purple, size: 32))),
              ),
            ),
          );
        },
      );
    }
    if (game == 'Ludo') return LudoBoard(state: state, enabled: enabled, onMove: onMove, playerOne: mark == 'X');
    if (game == 'Battleship') {
      if (state['phase'] == 'setup') {
        if (state['myReady'] == true) return const Center(child: Text('تم تأكيد أسطولك، في انتظار اللاعب الآخر...', textAlign: TextAlign.center));
        return BattleshipSetup(enabled: enabled, onConfirm: (ships) => onMove('fleet', ships));
      }
      final shots = List<Map<String,dynamic>>.from((state['myShots'] as List? ?? []).map((e)=>Map<String,dynamic>.from(e as Map)));
      return Column(children: [
        const Padding(padding: EdgeInsets.all(12), child: Text('Find all enemy ships', style: TextStyle(fontSize: 20,fontWeight: FontWeight.bold))),
        Expanded(child: GridView.builder(padding: const EdgeInsets.all(12),itemCount:64,gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:8,crossAxisSpacing:4,mainAxisSpacing:4),itemBuilder: (_,i) {
          final shot=shots.where((x)=>x['i']==i).firstOrNull;
          return InkWell(onTap: enabled && shot==null ? ()=>onMove('shot',i) : null, child: Container(decoration: BoxDecoration(color: shot==null?const Color(0xFF244B70):shot['hit']==true?pink:const Color(0xFF52677A),borderRadius: BorderRadius.circular(7),border: Border.all(color:Colors.white24)),child: Center(child: Icon(shot==null?Icons.water_drop_rounded:shot['hit']==true?Icons.close_rounded:Icons.circle_outlined,color:Colors.white,size:18))));
        })), const Padding(padding: EdgeInsets.only(bottom:12), child: Text('Pink = hit  •  Grey = miss', style: TextStyle(color:Colors.white70))),
      ]);
    }
    if (game == 'Hangman') {
      if (state['phase'] == 'setup') {
        return SecretWordBoard(enabled: enabled, onSubmit: (word) => onMove('secret', word));
      }
      final guessed = List<String>.from(state['guessed'] as List);
      final masked = state['masked'] as String;
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Guess their word', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          const SizedBox(height: 20),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            for (final ch in masked.split(''))
              Container(width: 42, height: 56, alignment: Alignment.center,
                decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(16), border: Border.all(color: purple)),
                child: Text(ch == '_' ? '·' : ch, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 18),
          Text('Wrong letters: ${state['wrong']}', style: const TextStyle(color: Colors.white70)),
          const SizedBox(height: 20),
          Wrap(spacing: 6, runSpacing: 8, alignment: WrapAlignment.center,
            children: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('').map((letter) => SizedBox(
              width: 43, height: 48,
              child: FilledButton(
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, backgroundColor: panel),
                onPressed: !enabled || guessed.contains(letter) ? null : () => onMove('letter', letter),
                child: Text(letter),
              ),
            )).toList()),
          if ((state['winner'] ?? '') != '') Text('Result: ${state['winner']} • ${state['answer']}', style: const TextStyle(color: pink)),
        ],
      );
    }
    return _MastermindBoard(
      enabled: enabled,
      setup: state['phase'] == 'setup',
      guesses: List<Map<String, dynamic>>.from((state['guesses'] as List).map((item) => Map<String, dynamic>.from(item as Map))),
      answer: state['answer'] as String?,
      winner: state['winner'] as String? ?? '',
      onGuess: (value) => onMove(state['phase'] == 'setup' ? 'secret' : 'guess', value),
    );
  }
}



class BattleshipSetup extends StatefulWidget {
  final bool enabled;
  final ValueChanged<List<List<int>>> onConfirm;
  const BattleshipSetup({super.key,required this.enabled,required this.onConfirm});
  @override State<BattleshipSetup> createState()=>_BattleshipSetupState();
}
class _BattleshipSetupState extends State<BattleshipSetup>{
  final lengths=[5,4,3,2,2];
  final ships=<List<int>>[];
  int selected=0;
  bool horizontal=true;
  List<int> preview=[];
  void tapCell(int cell){
    if(!widget.enabled||selected>=5)return;
    final nextSelected=preview.isNotEmpty?selected+1:selected;
    if(nextSelected>=5)return;
    final row=cell~/8,col=cell%8,len=lengths[nextSelected];
    final cells=List<int>.generate(len,(i)=>horizontal?row*8+col+i:(row+i)*8+col);
    if((horizontal&&col+len>8)||(!horizontal&&row+len>8))return;
    final used=ships.expand((x)=>x).toSet();
    if(preview.isNotEmpty)used.addAll(preview);
    if(cells.any(used.contains))return;
    setState((){
      if(preview.isNotEmpty){ships.add(preview);selected=nextSelected;}
      preview=cells;
    });
  }
  void reset(){setState((){ships.clear();preview=[];selected=0;});}
  @override Widget build(BuildContext context){
    final used=ships.expand((x)=>x).toSet(),current=preview.toSet();
    final ready=selected==4&&preview.isNotEmpty;
    return Column(children:[
      const SizedBox(height:8),
      const Text('وزّع سفنك بنفسك',style:TextStyle(fontSize:23,fontWeight:FontWeight.bold)),
      Text(selected<5?'السفينة رقم ${selected+1} • الطول ${lengths[selected]}':'الأسطول جاهز',style:const TextStyle(color:Colors.white70)),
      const SizedBox(height:8),
      Wrap(spacing:8,children:[
        OutlinedButton.icon(onPressed:widget.enabled?()=>setState(()=>horizontal=!horizontal):null,icon:const Icon(Icons.screen_rotation),label:Text(horizontal?'أفقي':'رأسي')),
        OutlinedButton.icon(onPressed:widget.enabled&&preview.isNotEmpty?()=>setState(()=>preview=[]):null,icon:const Icon(Icons.undo),label:const Text('إلغاء الاختيار')),
        OutlinedButton(onPressed:widget.enabled?reset:null,child:const Text('إعادة التوزيع')),
      ]),
      Expanded(child:Center(child:AspectRatio(aspectRatio:1,child:GridView.builder(
        padding:const EdgeInsets.all(10),itemCount:64,
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:8,crossAxisSpacing:3,mainAxisSpacing:3),
        itemBuilder:(context,i){
          final isCurrent=current.contains(i),isUsed=used.contains(i);
          return InkWell(onTap:widget.enabled&&selected<5?()=>tapCell(i):null,
            child:Container(decoration:BoxDecoration(color:isCurrent?pink:isUsed?purple:const Color(0xFF244B70),borderRadius:BorderRadius.circular(6),border:Border.all(color:Colors.white24)),
              child:(isCurrent||isUsed)?const Icon(Icons.directions_boat,color:Colors.white,size:17):null));
        })))),
      Padding(padding:const EdgeInsets.all(12),child:FilledButton.icon(
        onPressed:widget.enabled&&ready?()=>widget.onConfirm([...ships,preview]):null,
        icon:const Icon(Icons.check_circle),label:const Text('تأكيد الأسطول'))),
    ]);
  }
}


class LudoBoard extends StatelessWidget {
  final Map<String,dynamic> state;
  final bool enabled,playerOne;
  final Future<void> Function(String,dynamic) onMove;
  const LudoBoard({super.key,required this.state,required this.enabled,required this.onMove,required this.playerOne});
  static const track=<List<int>>[
    [6,1],[6,2],[6,3],[6,4],[6,5],[5,6],[4,6],[3,6],[2,6],[1,6],[0,6],[0,7],[0,8],
    [1,8],[2,8],[3,8],[4,8],[5,8],[6,9],[6,10],[6,11],[6,12],[6,13],[6,14],[7,14],[8,14],
    [8,13],[8,12],[8,11],[8,10],[8,9],[9,8],[10,8],[11,8],[12,8],[13,8],[14,8],[14,7],[14,6],
    [13,6],[12,6],[11,6],[10,6],[9,6],[8,5],[8,4],[8,3],[8,2],[8,1],[8,0],[7,0],[6,0]
  ];
  static const safe={0,8,13,21,26,34,39,47};
  static const homesOne=[[2,2],[2,4],[4,2],[4,4]];
  static const homesTwo=[[10,10],[10,12],[12,10],[12,12]];
  static const laneOne=[[7,1],[7,2],[7,3],[7,4],[7,5],[7,7]];
  static const laneTwo=[[7,13],[7,12],[7,11],[7,10],[7,9],[7,7]];
  @override Widget build(BuildContext context){
    final mine=List<int>.from(state['myTokens'] as List? ?? [-1,-1,-1,-1]);
    final theirs=List<int>.from(state['opponentTokens'] as List? ?? [-1,-1,-1,-1]);
    final dice=state['dice'] as int? ?? 0;
    final start=playerOne?0:26,enemyStart=playerOne?26:0;
    final mineHome=playerOne?homesOne:homesTwo,enemyHome=playerOne?homesTwo:homesOne;
    final mineLane=playerOne?laneOne:laneTwo,enemyLane=playerOne?laneTwo:laneOne;
    final mineColor=playerOne?pink:purple,enemyColor=playerOne?purple:pink;
    bool canMove(int p)=>p==-1?dice==6:p<57&&p+dice<=57;
    final ownAt=<String,List<int>>{},enemyAt=<String,List<int>>{};
    String key(List<int> cell)=>'${cell[0]},${cell[1]}';
    for(var i=0;i<4;i++){
      final p=mine[i];
      final cell=p==-1?mineHome[i]:p<52?track[(start+p)%52]:mineLane[p-52];
      (ownAt[key(cell)]??=[]).add(i);
      final q=theirs[i];
      final enemyCell=q==-1?enemyHome[i]:q<52?track[(enemyStart+q)%52]:enemyLane[q-52];
      (enemyAt[key(enemyCell)]??=[]).add(i);
    }
    final trackKeys=track.map(key).toSet();
    final laneOneKeys=laneOne.map(key).toSet(),laneTwoKeys=laneTwo.map(key).toSet();
    return Column(children:[
      Padding(padding:const EdgeInsets.all(7),child:Row(mainAxisAlignment:MainAxisAlignment.spaceEvenly,children:[
        Text('أنت • ${mine.where((p)=>p==57).length}/4',style:TextStyle(color:mineColor,fontWeight:FontWeight.bold)),
        Container(width:54,height:54,alignment:Alignment.center,decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(14)),child:Text(dice==0?'🎲':'$dice',style:const TextStyle(color:bg,fontSize:28,fontWeight:FontWeight.bold))),
        Text('الخصم • ${theirs.where((p)=>p==57).length}/4',style:TextStyle(color:enemyColor,fontWeight:FontWeight.bold)),
      ])),
      Expanded(child:Center(child:AspectRatio(aspectRatio:1,child:GridView.builder(
        physics:const NeverScrollableScrollPhysics(),padding:const EdgeInsets.all(3),itemCount:225,
        gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:15),
        itemBuilder:(context,index){
          final r=index~/15,c=index%15,k='$r,$c';
          final onTrack=trackKeys.contains(k),isOneLane=laneOneKeys.contains(k),isTwoLane=laneTwoKeys.contains(k);
          final inOneBase=r>=1&&r<=5&&c>=1&&c<=5,inTwoBase=r>=9&&r<=13&&c>=9&&c<=13;
          final isCenter=r>=6&&r<=8&&c>=6&&c<=8;
          Color color=Colors.transparent;
          if(onTrack)color=safe.contains(track.indexWhere((cell)=>cell[0]==r&&cell[1]==c))?const Color(0xFFFFD166):panel;
          if(isOneLane)color=pink.withOpacity(.45);
          if(isTwoLane)color=purple.withOpacity(.45);
          if(inOneBase)color=pink.withOpacity(.13);
          if(inTwoBase)color=purple.withOpacity(.13);
          if(isCenter)color=const Color(0xFF4A365E);
          final own=ownAt[k]??[],enemy=enemyAt[k]??[];
          final tokenWidgets=<Widget>[];
          for(final _ in own)tokenWidgets.add(Container(width:12,height:12,decoration:BoxDecoration(color:mineColor,shape:BoxShape.circle,border:const Border.fromBorderSide(BorderSide(color:Colors.white,width:1)))));
          for(final _ in enemy)tokenWidgets.add(Container(width:12,height:12,decoration:BoxDecoration(color:enemyColor,shape:BoxShape.circle,border:const Border.fromBorderSide(BorderSide(color:Colors.white,width:1)))));
          final ownToken=own.isNotEmpty?own.first:null;
          return InkWell(
            onTap:enabled&&dice>0&&ownToken!=null&&canMove(mine[ownToken])?()=>onMove('token',ownToken):null,
            child:Container(margin:const EdgeInsets.all(.35),decoration:BoxDecoration(color:color,border:Border.all(color:onTrack||isOneLane||isTwoLane?Colors.white24:Colors.transparent,width:.4)),
              child:tokenWidgets.isEmpty?((isCenter&&r==7&&c==7)?const Center(child:Icon(Icons.star,color:Colors.amber,size:18)):null):Center(child:Wrap(spacing:0,runSpacing:0,children:tokenWidgets.take(4).toList()))));
        },
      )))),
      Padding(padding:const EdgeInsets.symmetric(vertical:5),child:Wrap(spacing:5,children:[for(var i=0;i<4;i++)ActionChip(
        backgroundColor:mine[i]==57?Colors.green:panel,
        label:Text('قطعة ${i+1} • ${mine[i]==-1?'البيت':mine[i]==57?'وصلت':mine[i]+1}',style:const TextStyle(color:Colors.white,fontSize:11)),
        onPressed:enabled&&dice>0&&canMove(mine[i])?()=>onMove('token',i):null)])),
      Padding(padding:const EdgeInsets.all(6),child:FilledButton.icon(onPressed:enabled&&dice==0?()=>onMove('roll',true):null,icon:const Icon(Icons.casino),label:const Text('ارمِ النرد'))),
      const Text('6 لإخراج القطعة • الخانات الذهبية آمنة • أكل قطعة الخصم يعيدها للبيت',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70,fontSize:11)),
    ]);
  }
}

class DrawingBoard extends StatefulWidget {
  final Map<String, dynamic> state;
  final bool enabled;
  final Future<void> Function(String, dynamic) onMove;
  const DrawingBoard({super.key, required this.state, required this.enabled, required this.onMove});
  @override
  State<DrawingBoard> createState() => _DrawingBoardState();
}
class _DrawingBoardState extends State<DrawingBoard> {
  final guess = TextEditingController();
  Timer? _clock;
  Timer? _strokeFlushTimer;
  List<Map<String,dynamic>> live = [];
  int _sentPointCount = 0;
  String color = 'white';
  Future<void> _sendQueue = Future<void>.value();
  static const colors = {'white':Colors.white,'pink':pink,'purple':purple,'yellow':Colors.yellow,'blue':Colors.lightBlue,'green':Colors.lightGreen};
  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() {}); });
  }
  @override
  void dispose(){_clock?.cancel();_strokeFlushTimer?.cancel();guess.dispose();super.dispose();}
  @override
  Widget build(BuildContext context) {
    final drawer = widget.state['isDrawer'] == true;
    final phase = widget.state['phase'];
    final strokes = List<List<dynamic>>.from((widget.state['strokes'] as List? ?? []).map((s)=>List<dynamic>.from(s as List)));
    final deadline = (widget.state['deadline'] as num?)?.toInt() ?? 0;
    final remaining = deadline > 0 ? ((deadline - DateTime.now().millisecondsSinceEpoch) / 1000).ceil().clamp(0, 60) : 0;
    final lastGuess = widget.state['lastGuess'] as Map?;
    final showWrong = lastGuess != null && lastGuess['correct'] == false &&
        DateTime.now().millisecondsSinceEpoch - ((lastGuess['at'] as num?)?.toInt() ?? 0) < 4000;
    if (phase == 'finished') {
      return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.emoji_events_rounded,size:72,color:Colors.amber),
        const SizedBox(height:12),
        const Text('انتهت اللعبة!',style:TextStyle(fontSize:28,fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        const Text('أول لاعب وصل إلى ٥ نقاط هو الفائز',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70,fontSize:17)),
      ]));
    }
    if (phase == 'choose' && drawer) {
      final options=List<String>.from(widget.state['myOptions'] as List? ?? []);
      return Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[
        const Icon(Icons.lightbulb_rounded,size:60,color:Colors.yellow),
        const Text('اختار كلمة ترسمها',style:TextStyle(fontSize:24,fontWeight:FontWeight.bold)),
        if ((widget.state['lastRoundResult'] ?? '').toString().isNotEmpty) Padding(padding:const EdgeInsets.only(bottom:12),child:Text(widget.state['lastRoundResult'].toString(),style:const TextStyle(color:Colors.amber,fontSize:17,fontWeight:FontWeight.bold))),
        const SizedBox(height:18),
        for(final word in options) Padding(padding:const EdgeInsets.only(bottom:10),child:SizedBox(width:double.infinity,child:FilledButton(onPressed:widget.enabled?()=>widget.onMove('choose',word):null,child:Text(word,style:const TextStyle(fontSize:19))))),
      ])));
    }
    if (phase == 'choose') return Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
      if ((widget.state['lastRoundResult'] ?? '').toString().isNotEmpty) Text(widget.state['lastRoundResult'].toString(),style:const TextStyle(color:Colors.amber,fontSize:18,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),const Text('مستني الرسام يختار كلمة...')
    ]));
    return Column(children:[
      Padding(padding:const EdgeInsets.all(10),child:Column(children:[
        Text(drawer?'ارسم الكلمة: ${widget.state['myWord']??''}':'خمن الرسمة!',style:const TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
        const SizedBox(height:5),
        Text('الوقت المتبقي: $remaining ثانية',style:TextStyle(color:remaining<=10?Colors.orangeAccent:Colors.white70,fontWeight:FontWeight.bold)),
        if(showWrong) const Text('إجابة غلط، حاول تاني',style:TextStyle(color:Colors.orangeAccent,fontWeight:FontWeight.bold)),
      ])),
      Expanded(child:LayoutBuilder(builder:(context,box){
        final size=Size(box.maxWidth,box.maxHeight);
        return GestureDetector(
          onPanStart:drawer&&widget.enabled?(d){
            final p=d.localPosition;
            _strokeFlushTimer?.cancel();
            _sentPointCount=0;
            setState(()=>live=[{'x':(p.dx/size.width).clamp(0.0,1.0),'y':(p.dy/size.height).clamp(0.0,1.0),'c':color,'w':4}]);
            _strokeFlushTimer=Timer.periodic(const Duration(milliseconds:250),(_)=>_flushStrokeChunk());
          }:null,
          onPanUpdate:drawer&&widget.enabled?(d){
            final p=d.localPosition;
            setState(()=>live=[...live,{'x':(p.dx/size.width).clamp(0.0,1.0),'y':(p.dy/size.height).clamp(0.0,1.0),'c':color,'w':4}]);
          }:null,
          onPanEnd:drawer&&widget.enabled?(_)=>_finishStroke():null,
          onPanCancel:drawer&&widget.enabled?_finishStroke:null,
          child:Container(
            color:const Color(0xFF171126),
            width:double.infinity,
            child:CustomPaint(size:size,painter:_DrawingPainter(strokes,live),child:const SizedBox.expand()),
          ),
        );
      })),
      if(drawer) Padding(padding:const EdgeInsets.all(8),child:Row(children:[
        for(final entry in colors.entries) IconButton(onPressed:()=>setState(()=>color=entry.key),icon:Icon(Icons.circle,color:entry.value)),
        IconButton(onPressed:widget.enabled?_queueClear:null,icon:const Icon(Icons.delete_outline)),
      ])) else Padding(padding:const EdgeInsets.all(10),child:Row(children:[
        Expanded(child:TextField(controller:guess,decoration:const InputDecoration(hintText:'اكتب تخمينك',border:OutlineInputBorder()),onSubmitted:(_)=>_sendGuess())),
        const SizedBox(width:8),FilledButton(onPressed:widget.enabled?_sendGuess:null,child:const Text('خمن')),
      ])),
    ]);
  }
  void _flushStrokeChunk(){
    if(live.isEmpty || _sentPointCount>=live.length)return;
    var start=_sentPointCount==0?0:_sentPointCount-1;
    while(start<live.length){
      final end=(start+120).clamp(0,live.length);
      final chunk=List<Map<String,dynamic>>.from(live.sublist(start,end));
      if(chunk.isEmpty)break;
      _queueStroke(chunk);
      _sentPointCount=end;
      if(end>=live.length)break;
      start=end-1;
    }
  }
  Future<void> _finishStroke() async {
    _strokeFlushTimer?.cancel();
    _strokeFlushTimer=null;
    _flushStrokeChunk();
    await _sendQueue;
    if(mounted)setState(()=>live=[]);
    _sentPointCount=0;
  }
  void _queueStroke(List<Map<String,dynamic>> points){
    if(points.isEmpty)return;
    final chunk=List<Map<String,dynamic>>.from(points);
    _sendQueue=_sendQueue.then((_)=>widget.onMove('stroke',chunk));
  }
  void _queueClear(){
    _sendQueue=_sendQueue.then((_)=>widget.onMove('clear',true));
  }
  void _sendGuess(){final value=guess.text.trim();if(value.isNotEmpty){widget.onMove('guess',value);guess.clear();}}
}
class _DrawingPainter extends CustomPainter {
  final List<List<dynamic>> strokes;
  final List<Map<String,dynamic>> live;
  _DrawingPainter(this.strokes,this.live);
  static const palette={'pink':pink,'purple':purple,'white':Colors.white,'yellow':Colors.yellow,'blue':Colors.lightBlue,'green':Colors.lightGreen};
  @override
  void paint(Canvas canvas,Size size){
    for(final stroke in [...strokes,if(live.isNotEmpty)live]) {
      final points=stroke.map((p)=>Map<String,dynamic>.from(p as Map)).toList();
      if(points.isEmpty)continue;
      final paint=Paint();
      paint.color=palette[points.first['c']] ?? Colors.white;
      paint.strokeWidth=(points.first['w'] as num).toDouble();
      paint.strokeCap=StrokeCap.round;
      paint.style=PaintingStyle.stroke;
      if(points.length==1){final p=points.first;canvas.drawCircle(Offset((p['x'] as num)*size.width,(p['y'] as num)*size.height),paint.strokeWidth/2,paint..style=PaintingStyle.fill);}
      else {final path=Path()..moveTo((points.first['x'] as num)*size.width,(points.first['y'] as num)*size.height);for(final p in points.skip(1)){path.lineTo((p['x'] as num)*size.width,(p['y'] as num)*size.height);}canvas.drawPath(path,paint);}
    }
  }
  @override bool shouldRepaint(covariant _DrawingPainter old)=>true;
}

class _MastermindBoard extends StatefulWidget {
  final bool enabled;
  final bool setup;
  final List<Map<String, dynamic>> guesses;
  final String? answer;
  final String winner;
  final ValueChanged<String> onGuess;
  const _MastermindBoard({required this.enabled, required this.setup, required this.guesses, required this.answer, required this.winner, required this.onGuess});

  @override
  State<_MastermindBoard> createState() => _MastermindBoardState();
}

class _MastermindBoardState extends State<_MastermindBoard> {
  static const palette = [
    Color(0xFFFF547D), Color(0xFFFFCB4D), Color(0xFF48D6A0),
    Color(0xFF53A8FF), Color(0xFFB47CFF), Color(0xFFFF934F),
  ];
  String selected = '';
  void choose(int i) {
    if (!widget.enabled || selected.length >= 4) return;
    setState(() => selected += i.toString());
  }
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(widget.setup ? 'Choose your secret colors' : 'Build your color guess', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
      Text(widget.setup ? 'Your opponent will try to guess these.' : 'Pick four colors, then submit your guess.', style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 20),
      Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: List.generate(4, (i) =>
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 48, height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i < selected.length ? palette[int.parse(selected[i])] : panel,
            border: Border.all(color: Colors.white24, width: 2),
          ),
        ),
      )),
      const SizedBox(height: 20),
      Wrap(
        alignment: WrapAlignment.center, spacing: 12, runSpacing: 12,
        children: List.generate(palette.length, (i) => InkWell(
          onTap: widget.enabled && selected.length < 4 ? () => choose(i) : null,
          customBorder: const CircleBorder(),
          child: Container(width: 46, height: 46, decoration: BoxDecoration(
            shape: BoxShape.circle, color: palette[i],
            border: Border.all(color: Colors.white38, width: 2),
          )),
        )),
      ),
      const SizedBox(height: 18),
      Row(children: [
        TextButton.icon(onPressed: widget.enabled && selected.isNotEmpty ? () => setState(() => selected = selected.substring(0, selected.length - 1)) : null,
          icon: const Icon(Icons.backspace_outlined), label: const Text('Undo')),
        const Spacer(),
        FilledButton(onPressed: widget.enabled && selected.length == 4 ? () {
          widget.onGuess(selected);
          setState(() => selected = '');
        } : null, child: Text(widget.setup ? 'Lock secret' : 'Submit guess')),
      ]),
      if (widget.winner.isNotEmpty) Text('Result: ${widget.winner}', style: const TextStyle(color: pink, fontSize: 20)),
      const SizedBox(height: 18),
      for (final guess in widget.guesses.reversed)
        Card(
          color: panel,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, children: guess['value'].toString().split('').where((v) => int.tryParse(v) != null && int.parse(v) < palette.length).map((v) =>
                CircleAvatar(radius: 13, backgroundColor: palette[int.parse(v)]),
              ).toList()),
              const SizedBox(height: 8),
              Text('Exact: ${guess['exact']}  •  Misplaced: ${guess['misplaced']}', style: const TextStyle(color: Colors.white70)),
            ]),
          ),
        ),
    ],
  );
}

class SecretWordBoard extends StatefulWidget {
  final bool enabled;
  final ValueChanged<String> onSubmit;
  const SecretWordBoard({super.key, required this.enabled, required this.onSubmit});
  @override
  State<SecretWordBoard> createState() => _SecretWordBoardState();
}
class _SecretWordBoardState extends State<SecretWordBoard> {
  final controller = TextEditingController();
  @override
  void dispose() { controller.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const Icon(Icons.lock_outline_rounded, size: 64, color: pink),
      const SizedBox(height: 18),
      const Text('Choose your secret word', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
      const Text('Enter 5 English letters. Your opponent will guess them.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
      const SizedBox(height: 20),
      TextField(controller: controller, enabled: widget.enabled, obscureText: true, maxLength: 5,
        textCapitalization: TextCapitalization.characters,
        decoration: const InputDecoration(hintText: '5-letter word', border: OutlineInputBorder()),
        onChanged: (_) => setState(() {})),
      FilledButton(onPressed: widget.enabled && RegExp(r'^[A-Za-z]{5}$').hasMatch(controller.text.trim())
        ? () => widget.onSubmit(controller.text.trim().toUpperCase()) : null,
        child: const Text('Lock secret')),
    ],
  );
}

class GameIllustration extends StatelessWidget {
  final String game;
  const GameIllustration({super.key, required this.game});
  Widget tile(Widget child, Color color, {double size = 42}) => Container(
    width: size, height: size, alignment: Alignment.center,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Colors.white38),
      boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 4))]),
    child: child,
  );
  @override
  Widget build(BuildContext context) {
    if (game == 'Memory') {
      return SizedBox(width: 92, height: 82, child: Stack(alignment: Alignment.center, children: [
        Transform.translate(offset: const Offset(-15, 0), child: Transform.rotate(angle: -0.22, child: tile(const Icon(Icons.auto_awesome, color: Colors.white, size: 30), const Color(0xFF8F61E5), size: 58))),
        Transform.translate(offset: const Offset(15, 3), child: Transform.rotate(angle: 0.18, child: tile(const Icon(Icons.favorite_rounded, color: Colors.white, size: 30), const Color(0xFFFF72AE), size: 58))),
      ]));
    }
    if (game == 'XO') {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        Transform.rotate(angle: -0.12, child: tile(const Text('X', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)), const Color(0xFF8C76FF))),
        const SizedBox(width: 4),
        Transform.rotate(angle: 0.12, child: tile(const Text('O', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900)), const Color(0xFFFF77B4))),
      ]);
    }
    if (game == 'Hangman') {
      return Transform.rotate(angle: -0.08, child: tile(const Text('A ?', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)), const Color(0xFF38BAA5), size: 74));
    }
    if (game == 'Ludo') {
      return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.casino_rounded,size:68,color:Colors.white)));
    }
    if (game == 'Battleship') {
      return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.directions_boat_filled_rounded,size:68,color:Colors.white)));
    }
    if (game == 'ارسم وخمّن') return SizedBox(width:90,height:76,child:Center(child:Icon(Icons.brush_rounded,size:68,color:Colors.white)));
    if (game == 'Mastermind') {
      const colors = [
        Color(0xFFFFCE56),
        Color(0xFFFF729F),
        Color(0xFF66D8EF),
        Color(0xFFB398FF),
      ];
      return SizedBox(
        width: 86,
        height: 78,
        child: GridView.count(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          crossAxisCount: 2,
          mainAxisSpacing: 7,
          crossAxisSpacing: 7,
          children: colors.map<Widget>((c) {
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -0.5),
                  colors: [Colors.white, c, c],
                ),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3)),
                ],
              ),
            );
          }).toList(),
        ),
      );
    }
    return SizedBox(width: 90, height: 76, child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: const Color(0xFF648BFF), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.white38)),
      child: GridView.count(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, crossAxisCount: 4, mainAxisSpacing: 4, crossAxisSpacing: 4,
        children: List.generate(12, (i) => DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, color: i == 5 || i == 10 ? const Color(0xFFFFD15C) : i == 8 || i == 9 ? pink : bg))),
      ),
    ));
  }
}
