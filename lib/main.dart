import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const ArenaApp());

const _background = Color(0xFF070B18);
const _panel = Color(0xFF121B31);
const _cyan = Color(0xFF55E6FF);
const _pink = Color(0xFFFF5FA2);
const _muted = Color(0xFF9AA8C7);

class ArenaApp extends StatelessWidget {
  const ArenaApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'ساحة الأبطال',
        theme: ThemeData.dark(useMaterial3: true).copyWith(
          scaffoldBackgroundColor: _background,
          colorScheme: const ColorScheme.dark(primary: _cyan, secondary: _pink),
        ),
        home: const ArenaPage(),
      );
}

enum PlayMode { computer, friend }
enum Level { easy, hard, impossible }
enum ArenaTheme { neon, hacker, water, space }
enum LauncherIcon { neon, hacker, water, space }

class _Snapshot {
  _Snapshot(this.board, this.turn, this.winner, this.line, this.x, this.o, this.draws);
  final List<String> board;
  final String turn;
  final String? winner;
  final List<int> line;
  final int x, o, draws;
}

class ArenaPage extends StatefulWidget {
  const ArenaPage({super.key});
  @override
  State<ArenaPage> createState() => _ArenaPageState();
}

class _ArenaPageState extends State<ArenaPage> with SingleTickerProviderStateMixin {
  final math.Random _random = math.Random();
  final AudioPlayer _audio = AudioPlayer();
  late final AnimationController _motion;
  List<String> _board = List.filled(9, '');
  final List<_Snapshot> _history = [];
  String _turn = 'X';
  String? _winner;
  List<int> _winningLine = [];
  PlayMode _mode = PlayMode.computer;
  Level _level = Level.hard;
  ArenaTheme _theme = ArenaTheme.neon;
  LauncherIcon _icon = LauncherIcon.neon;
  int _xScore = 0, _oScore = 0, _draws = 0;
  bool _thinking = false, _sound = true, _effects = true;
  int _generation = 0;

  Color get _accent => switch (_theme) {
        ArenaTheme.neon => _cyan,
        ArenaTheme.hacker => const Color(0xFF39FF88),
        ArenaTheme.water => const Color(0xFF35DDF2),
        ArenaTheme.space => const Color(0xFFB78CFF),
      };
  Color get _secondary => _theme == ArenaTheme.hacker ? const Color(0xFFB4FF5A) : _pink;
  String get _status {
    if (_winner == 'draw') return 'تعادل! مباراة قوية 🤝';
    if (_winner != null) return _mode == PlayMode.computer && _winner == 'O' ? 'الكمبيوتر كسب الجولة!' : 'اللاعب $_winner كسب الجولة!';
    if (_thinking) return 'الكمبيوتر بيفكر...';
    return _mode == PlayMode.computer && _turn == 'O' ? 'دور الكمبيوتر...' : 'دور اللاعب $_turn';
  }

  @override
  void initState() {
    super.initState();
    _motion = AnimationController(vsync: this, duration: const Duration(seconds: 18))..repeat();
    _loadSettings();
  }

  @override
  void dispose() {
    _generation++;
    _motion.dispose();
    _audio.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _theme = ArenaTheme.values.firstWhere((e) => e.name == prefs.getString('theme'), orElse: () => ArenaTheme.neon);
      _icon = LauncherIcon.values.firstWhere((e) => e.name == prefs.getString('icon'), orElse: () => LauncherIcon.neon);
      _sound = prefs.getBool('sound') ?? true;
      _effects = prefs.getBool('effects') ?? true;
    });
  }

  Future<void> _savePreference(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value is bool) { await prefs.setBool(key, value); }
    if (value is String) { await prefs.setString(key, value); }
  }

  Future<void> _playSound(String name) async {
    if (!_sound) return;
    try {
      await _audio.stop();
      await _audio.play(AssetSource('sounds/$name.wav'));
    } catch (_) {
      // Audio is optional; gameplay remains available if the device audio service fails.
    }
  }

  void _saveSnapshot() => _history.add(_Snapshot(List.of(_board), _turn, _winner,
      List.of(_winningLine), _xScore, _oScore, _draws));

  void _play(int index) {
    if (_board[index].isNotEmpty || _winner != null || _thinking ||
        (_mode == PlayMode.computer && _turn == 'O')) return;
    _saveSnapshot();
    setState(() {
      _board[index] = _turn;
      _checkEnd();
      if (_winner == null) _turn = _turn == 'X' ? 'O' : 'X';
    });
    _playSound(_winner == null ? 'place' : (_winner == 'draw' ? 'draw' : 'win'));
    if (_mode == PlayMode.computer && _winner == null && _turn == 'O') {
      final generation = _generation;
      setState(() => _thinking = true);
      Future.delayed(const Duration(milliseconds: 430), () {
        if (!mounted || generation != _generation || _winner != null) return;
        final move = _computerMove();
        setState(() {
          if (move >= 0) _board[move] = 'O';
          _checkEnd();
          if (_winner == null) _turn = 'X';
          _thinking = false;
        });
        _playSound(_winner == null ? 'place' : (_winner == 'draw' ? 'draw' : 'win'));
      });
    }
  }

  void _checkEnd() {
    const lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
    for (final line in lines) {
      final mark = _board[line[0]];
      if (mark.isNotEmpty && mark == _board[line[1]] && mark == _board[line[2]]) {
        _winner = mark;
        _winningLine = line;
        if (mark == 'X') { _xScore++; } else { _oScore++; }
        return;
      }
    }
    if (!_board.contains('')) {
      _winner = 'draw';
      _draws++;
    }
  }

  String? _winnerFor(List<String> board) {
    const lines = [[0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6]];
    for (final line in lines) {
      final mark = board[line[0]];
      if (mark.isNotEmpty && mark == board[line[1]] && mark == board[line[2]]) return mark;
    }
    return null;
  }

  int _computerMove() {
    final empty = [for (var i = 0; i < 9; i++) if (_board[i].isEmpty) i];
    if (empty.isEmpty) return -1;
    if (_level == Level.easy) return empty[_random.nextInt(empty.length)];
    if (_level == Level.hard) {
      for (final mark in ['O', 'X']) {
        for (final index in empty) {
          _board[index] = mark;
          final wins = _winnerFor(_board) == mark;
          _board[index] = '';
          if (wins) return index;
        }
      }
      if (_board[4].isEmpty) return 4;
      final corners = [0, 2, 6, 8].where((i) => _board[i].isEmpty).toList();
      if (corners.isNotEmpty) return corners[_random.nextInt(corners.length)];
      return empty[_random.nextInt(empty.length)];
    }
    var best = -999;
    final bestMoves = <int>[];
    for (final index in empty) {
      _board[index] = 'O';
      final score = _minimax(false, 0);
      _board[index] = '';
      if (score > best) { best = score; bestMoves..clear()..add(index); }
      else if (score == best) { bestMoves.add(index); }
    }
    return bestMoves[_random.nextInt(bestMoves.length)];
  }

  int _minimax(bool maximizing, int depth) {
    final result = _winnerFor(_board);
    if (result == 'O') return 10 - depth;
    if (result == 'X') return depth - 10;
    if (!_board.contains('')) return 0;
    var best = maximizing ? -999 : 999;
    for (var i = 0; i < 9; i++) {
      if (_board[i].isNotEmpty) continue;
      _board[i] = maximizing ? 'O' : 'X';
      final score = _minimax(!maximizing, depth + 1);
      _board[i] = '';
      best = maximizing ? (score > best ? score : best) : (score < best ? score : best);
    }
    return best;
  }

  void _undo() {
    if (_history.isEmpty || _thinking) return;
    final previous = _history.removeLast();
    setState(() {
      _board = List.of(previous.board);
      _turn = previous.turn;
      _winner = previous.winner;
      _winningLine = List.of(previous.line);
      _xScore = previous.x;
      _oScore = previous.o;
      _draws = previous.draws;
    });
    _playSound('undo');
  }

  void _newRound({bool clearScores = false}) {
    _generation++;
    setState(() {
      _board = List.filled(9, '');
      _turn = 'X';
      _winner = null;
      _winningLine = [];
      _thinking = false;
      _history.clear();
      if (clearScores) { _xScore = 0; _oScore = 0; _draws = 0; }
    });
  }

  void _changeMode(PlayMode mode) {
    if (_mode == mode) return;
    setState(() => _mode = mode);
    _newRound();
  }

  Future<void> _changeLauncherIcon(LauncherIcon icon) async {
    try {
      await const MethodChannel('xo_arena/launcher').invokeMethod<bool>('setIcon', {'icon': icon.name});
      if (mounted) setState(() => _icon = icon);
      await _savePreference('icon', icon.name);
      _snack('تم تغيير أيقونة التطبيق. قد تحتاج الشاشة الرئيسية لحظات لتحديثها.');
    } on PlatformException catch (e) {
      _snack('تعذر تغيير الأيقونة: ${e.message ?? 'خطأ غير معروف'}');
    } catch (_) {
      _snack('تغيير الأيقونة متاح في نسخة أندرويد المثبتة فقط.');
    }
  }

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  void _openSettings() => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: const Color(0xFF10182B),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (sheetContext) => StatefulBuilder(builder: (context, refresh) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Center(child: Container(width: 42, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(5)))),
              const SizedBox(height: 18),
              const Text('مركز التحكم', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
              const SizedBox(height: 18),
              const Text('اختر أجواء اللعبة', style: TextStyle(color: _muted, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: ArenaTheme.values.map((theme) => _themeChoice(theme, () { setState(() => _theme = theme); _savePreference('theme', theme.name); refresh(() {}); })).toList()),
              const SizedBox(height: 22),
              const Text('أيقونة التطبيق الخارجية', style: TextStyle(color: _muted, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              Wrap(spacing: 9, runSpacing: 9, children: LauncherIcon.values.map((icon) => _iconChoice(icon, () { Navigator.pop(sheetContext); _changeLauncherIcon(icon); })).toList()),
              const SizedBox(height: 18),
              _settingSwitch('المؤثرات الصوتية', Icons.volume_up_rounded, _sound, (v) { setState(() => _sound = v); _savePreference('sound', v); refresh(() {}); if (v) _playSound('tap'); }),
              _settingSwitch('الحركة والمؤثرات البصرية', Icons.auto_awesome_rounded, _effects, (v) { setState(() => _effects = v); _savePreference('effects', v); refresh(() {}); }),
              const SizedBox(height: 12),
              TextButton.icon(onPressed: () { Navigator.pop(sheetContext); showAboutDialog(context: context, applicationName: 'ساحة الأبطال', applicationVersion: '2.0', applicationLegalese: 'لعبة إكس أو عربية تعمل بدون إنترنت.'); }, icon: const Icon(Icons.info_outline), label: const Text('حول اللعبة')),
            ])),
          ),
        )),
      );

  Widget _themeChoice(ArenaTheme theme, VoidCallback onTap) {
    final color = switch (theme) { ArenaTheme.neon => _cyan, ArenaTheme.hacker => const Color(0xFF39FF88), ArenaTheme.water => const Color(0xFF35DDF2), ArenaTheme.space => const Color(0xFFB78CFF) };
    final label = switch (theme) { ArenaTheme.neon => 'نيون', ArenaTheme.hacker => 'هاكر', ArenaTheme.water => 'مياه', ArenaTheme.space => 'فضاء' };
    return GestureDetector(onTap: onTap, child: AnimatedContainer(duration: const Duration(milliseconds: 180), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11), decoration: BoxDecoration(color: color.withValues(alpha: _theme == theme ? .2 : .07), borderRadius: BorderRadius.circular(14), border: Border.all(color: _theme == theme ? color : Colors.white12, width: _theme == theme ? 1.6 : 1)), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.circle, size: 10, color: color), const SizedBox(width: 7), Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold))])));
  }

  Widget _iconChoice(LauncherIcon icon, VoidCallback onTap) {
    final color = switch (icon) { LauncherIcon.neon => _cyan, LauncherIcon.hacker => const Color(0xFF39FF88), LauncherIcon.water => const Color(0xFF35DDF2), LauncherIcon.space => const Color(0xFFB78CFF) };
    final label = switch (icon) { LauncherIcon.neon => 'نيون', LauncherIcon.hacker => 'هاكر', LauncherIcon.water => 'مياه', LauncherIcon.space => 'فضاء' };
    final selected = _icon == icon;
    return GestureDetector(onTap: onTap, child: Container(width: 70, padding: const EdgeInsets.symmetric(vertical: 10), decoration: BoxDecoration(color: color.withValues(alpha: .1), borderRadius: BorderRadius.circular(15), border: Border.all(color: selected ? color : Colors.white12)), child: Column(children: [Container(width: 34, height: 34, decoration: BoxDecoration(color: const Color(0xFF071326), borderRadius: BorderRadius.circular(11), border: Border.all(color: color)), child: Icon(switch (icon) { LauncherIcon.neon => Icons.bolt, LauncherIcon.hacker => Icons.terminal, LauncherIcon.water => Icons.water_drop, LauncherIcon.space => Icons.auto_awesome }, color: color)), const SizedBox(height: 6), Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold))])));
  }

  Widget _settingSwitch(String title, IconData icon, bool value, ValueChanged<bool> onChanged) => SwitchListTile.adaptive(contentPadding: EdgeInsets.zero, value: value, onChanged: onChanged, activeThumbColor: _accent, secondary: Icon(icon, color: _accent), title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)));

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(children: [
          Positioned.fill(child: AnimatedBuilder(animation: _motion, builder: (context, _) => CustomPaint(painter: _AtmospherePainter(progress: _motion.value, theme: _theme, enabled: _effects)))),
          SafeArea(child: LayoutBuilder(builder: (context, constraints) {
            final compact = constraints.maxHeight < 760;
            return Center(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 16), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 500), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Container(width: 49, height: 49, decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), gradient: LinearGradient(colors: [_accent, _secondary]), boxShadow: [BoxShadow(color: _accent.withValues(alpha: .25), blurRadius: 20)]), child: const Icon(Icons.grid_view_rounded, color: _background, size: 28)),
                const SizedBox(width: 12),
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('ساحة الأبطال', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)), Text('تحدّى الذكاء... أو صاحبك!', style: TextStyle(color: _muted, fontSize: 12))])),
                IconButton(onPressed: _openSettings, tooltip: 'الإعدادات', icon: Icon(Icons.tune_rounded, color: _accent, size: 27)),
              ]),
              SizedBox(height: compact ? 13 : 20),
              _scorePanel(),
              const SizedBox(height: 14),
              _modeSelector(),
              if (_mode == PlayMode.computer) ...[const SizedBox(height: 11), _levelSelector()],
              SizedBox(height: compact ? 12 : 18),
              Container(padding: const EdgeInsets.all(13), decoration: BoxDecoration(color: _panel.withValues(alpha: .93), borderRadius: BorderRadius.circular(27), border: Border.all(color: _accent.withValues(alpha: .22)), boxShadow: [BoxShadow(color: _accent.withValues(alpha: .10), blurRadius: 28, spreadRadius: 1)]), child: Column(children: [
                AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: Text(_status, key: ValueKey(_status), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: _winner == 'X' ? _accent : _winner == 'O' ? _secondary : Colors.white))),
                const SizedBox(height: 12),
                AspectRatio(aspectRatio: 1, child: GridView.builder(physics: const NeverScrollableScrollPhysics(), itemCount: 9, gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, crossAxisSpacing: 9, mainAxisSpacing: 9), itemBuilder: (context, i) {
                  final mark = _board[i];
                  final highlighted = _winningLine.contains(i);
                  final color = mark == 'X' ? _accent : _secondary;
                  return GestureDetector(
                    onTap: () => _play(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutBack,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: highlighted ? LinearGradient(colors: [color.withValues(alpha: .27), color.withValues(alpha: .08)]) : null,
                        color: highlighted ? null : const Color(0xFF0A1225),
                        border: Border.all(color: highlighted ? color : Colors.white.withValues(alpha: .07), width: highlighted ? 2 : 1),
                        boxShadow: highlighted && _effects ? [BoxShadow(color: color.withValues(alpha: .35), blurRadius: 22, spreadRadius: 1)] : [],
                      ),
                      child: Center(
                        child: AnimatedScale(
                          scale: mark.isEmpty ? .45 : 1,
                          duration: const Duration(milliseconds: 230),
                          curve: Curves.elasticOut,
                          child: AnimatedOpacity(
                            opacity: mark.isEmpty ? 0 : 1,
                            duration: const Duration(milliseconds: 130),
                            child: Text(mark, style: TextStyle(fontSize: compact ? 48 : 60, fontWeight: FontWeight.w900, color: color, shadows: _effects ? [Shadow(color: color.withValues(alpha: .7), blurRadius: 20)] : [])),
                          ),
                        ),
                      ),
                    ),
                  );
                })),
              ])),
              const SizedBox(height: 14),
              Row(children: [Expanded(child: _actionButton('جولة جديدة', Icons.refresh_rounded, () => _newRound(), true)), const SizedBox(width: 10), Expanded(child: _actionButton('تراجع', Icons.undo_rounded, _undo, false, disabled: _history.isEmpty || _thinking))]),
              const SizedBox(height: 12),
              Text('بدون إنترنت • بدون إعلانات • أجواء تتغير معاك', style: TextStyle(color: _muted.withValues(alpha: .8), fontSize: 11)),
            ]))));
          })),
        ]),
      );

  Widget _scorePanel() => Container(padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 9), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .055), borderRadius: BorderRadius.circular(21), border: Border.all(color: Colors.white.withValues(alpha: .08))), child: Row(children: [_score('X', 'اللاعب الأول', _xScore, _accent), _score('تعادل', 'تعادل', _draws, Colors.white), _score('O', _mode == PlayMode.computer ? 'الكمبيوتر' : 'اللاعب الثاني', _oScore, _secondary)]));
  Widget _score(String symbol, String label, int score, Color color) => Expanded(child: Column(children: [Text(symbol, style: TextStyle(color: color, fontSize: 17, fontWeight: FontWeight.w900)), const SizedBox(height: 3), Text('$score', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)), Text(label, style: const TextStyle(color: _muted, fontSize: 10), maxLines: 1, overflow: TextOverflow.ellipsis)]));
  Widget _modeSelector() => Container(padding: const EdgeInsets.all(4), decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)), child: Row(children: [_modeChoice('ضد الكمبيوتر', Icons.smart_toy_outlined, PlayMode.computer), _modeChoice('ضد صاحبك', Icons.people_alt_outlined, PlayMode.friend)]));
  Widget _modeChoice(String label, IconData icon, PlayMode mode) { final selected = _mode == mode; return Expanded(child: GestureDetector(onTap: () => _changeMode(mode), child: AnimatedContainer(duration: const Duration(milliseconds: 180), padding: const EdgeInsets.symmetric(vertical: 12), decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), gradient: selected ? LinearGradient(colors: [_accent.withValues(alpha: .35), _secondary.withValues(alpha: .22)]) : null), child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(icon, size: 17, color: selected ? _accent : _muted), const SizedBox(width: 6), Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: selected ? Colors.white : _muted))])))); }
  Widget _levelSelector() => Row(children: [const Text('مستوى الذكاء', style: TextStyle(color: _muted, fontSize: 12)), const Spacer(), _levelChip('سهل', Level.easy), const SizedBox(width: 6), _levelChip('صعب', Level.hard), const SizedBox(width: 6), _levelChip('مستحيل', Level.impossible)]);
  Widget _levelChip(String label, Level value) => GestureDetector(onTap: () { if (_level != value) { setState(() => _level = value); _newRound(); } }, child: AnimatedContainer(duration: const Duration(milliseconds: 160), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: _level == value ? _accent.withValues(alpha: .16) : _panel, borderRadius: BorderRadius.circular(11), border: Border.all(color: _level == value ? _accent : Colors.white.withValues(alpha: .07))), child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _level == value ? _accent : _muted))));
  Widget _actionButton(String label, IconData icon, VoidCallback action, bool primary, {bool disabled = false}) => ElevatedButton.icon(onPressed: disabled ? null : action, icon: Icon(icon, size: 19), label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)), style: ElevatedButton.styleFrom(backgroundColor: primary ? _accent : _panel, foregroundColor: primary ? _background : Colors.white, disabledBackgroundColor: _panel.withValues(alpha: .45), disabledForegroundColor: _muted.withValues(alpha: .4), padding: const EdgeInsets.symmetric(vertical: 15), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), elevation: 0));
}

class _AtmospherePainter extends CustomPainter {
  _AtmospherePainter({required this.progress, required this.theme, required this.enabled});
  final double progress;
  final ArenaTheme theme;
  final bool enabled;
  @override
  void paint(Canvas canvas, Size size) {
    final accent = switch (theme) { ArenaTheme.neon => _cyan, ArenaTheme.hacker => const Color(0xFF39FF88), ArenaTheme.water => const Color(0xFF35DDF2), ArenaTheme.space => const Color(0xFFB78CFF) };
    final glow = Paint()..shader = RadialGradient(colors: [accent.withValues(alpha: .16), accent.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: Offset(size.width * (.2 + .12 * math.sin(progress * math.pi * 2)), size.height * .22), radius: size.width * .72));
    canvas.drawRect(Offset.zero & size, Paint()..color = _background);
    canvas.drawRect(Offset.zero & size, glow);
    if (!enabled) return;
    if (theme == ArenaTheme.water) {
      for (var layer = 0; layer < 4; layer++) {
        final path = Path();
        final base = size.height * (.73 + layer * .065);
        path.moveTo(0, base);
        for (var x = 0.0; x <= size.width; x += 8) {
          final y = base + math.sin(x / 38 + progress * math.pi * 2 + layer) * (7 + layer * 2);
          path.lineTo(x, y);
        }
        path.lineTo(size.width, size.height); path.lineTo(0, size.height); path.close();
        canvas.drawPath(path, Paint()..color = accent.withValues(alpha: .035 + layer * .012));
      }
    }
    final particlePaint = Paint()..color = (theme == ArenaTheme.hacker ? const Color(0xFF39FF88) : accent).withValues(alpha: .28);
    for (var i = 0; i < 34; i++) {
      final x = ((i * 73.0) % size.width) + math.sin(progress * math.pi * 2 + i) * 9;
      final y = ((i * 137.0 - progress * size.height * (theme == ArenaTheme.hacker ? 1.2 : .35)) % size.height + size.height) % size.height;
      canvas.drawCircle(Offset(x, y), i % 5 == 0 ? 2 : 1, particlePaint);
    }
    if (theme == ArenaTheme.hacker) {
      final linePaint = Paint()..color = accent.withValues(alpha: .035)..strokeWidth = 1;
      for (var y = 0.0; y < size.height; y += 6) canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }
  @override
  bool shouldRepaint(covariant _AtmospherePainter old) => old.progress != progress || old.theme != theme || old.enabled != enabled;
}
