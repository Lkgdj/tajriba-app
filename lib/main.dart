import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(const JordyDropApp());
}

// ---------------------------------------------------------------------------
// Verified Release Constants (from https://nvzard.github.io/jordyjb/)
// ---------------------------------------------------------------------------

class DropConfig {
  // 12:00 AM Dec 25, 2026 NZDT (UTC+13) == 2:00 PM Dec 24, 2026 AST (UTC+3)
  static final DateTime targetUtc = DateTime.utc(2026, 12, 24, 11, 0, 0);
  // Start of countdown progress window
  static final DateTime startUtc = DateTime.utc(2026, 12, 23, 5, 50, 0);

  static const String countdownUrl = 'https://nvzard.github.io/jordyjb/';
  static const String announcementUrl =
      'https://x.com/couldbeautism/status/2135538928954626527';
  static const String developerHandle = '@couldbeautism';
}

// ---------------------------------------------------------------------------
// Native Bridge (Zero-dependency Swift/Kotlin MethodChannel)
// ---------------------------------------------------------------------------

class NativeBridge {
  static const MethodChannel _channel = MethodChannel('com.tajriba.drop/native');

  static Future<bool> requestNotificationPermission() async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> scheduleNotification({
    required String id,
    required String title,
    required String body,
    required double delaySeconds,
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>(
        'scheduleNotification',
        {
          'id': id,
          'title': title,
          'body': body,
          'delaySeconds': delaySeconds,
        },
      );
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> cancelNotification(String id) async {
    try {
      await _channel.invokeMethod<void>('cancelNotification', {'id': id});
    } catch (_) {}
  }

  static Future<bool> openUrl(String url) async {
    try {
      final result = await _channel.invokeMethod<bool>('openUrl', {'url': url});
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<String?> getDocumentsDir() async {
    try {
      return await _channel.invokeMethod<String>('getDocumentsDir');
    } catch (_) {
      return null;
    }
  }
}

// ---------------------------------------------------------------------------
// Data Models & Local JSON Store
// ---------------------------------------------------------------------------

class TimelineEvent {
  TimelineEvent({
    required this.id,
    required this.title,
    required this.detail,
    required this.timeLabel,
    this.timeUtc,
    this.isCustom = false,
    this.isMajor = false,
  });

  final String id;
  final String title;
  final String detail;
  final String timeLabel;
  final DateTime? timeUtc;
  final bool isCustom;
  final bool isMajor;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'detail': detail,
        'timeLabel': timeLabel,
        'timeUtc': timeUtc?.toIso8601String(),
        'isCustom': isCustom,
        'isMajor': isMajor,
      };

  factory TimelineEvent.fromJson(Map<String, dynamic> json) => TimelineEvent(
        id: json['id'] as String,
        title: json['title'] as String,
        detail: json['detail'] as String,
        timeLabel: json['timeLabel'] as String,
        timeUtc: json['timeUtc'] != null
            ? DateTime.tryParse(json['timeUtc'] as String)
            : null,
        isCustom: (json['isCustom'] as bool?) ?? false,
        isMajor: (json['isMajor'] as bool?) ?? false,
      );
}

class CustomShortcut {
  CustomShortcut({
    required this.id,
    required this.title,
    required this.value,
  });

  final String id;
  final String title;
  final String value;

  bool get isUrl =>
      value.startsWith('http://') ||
      value.startsWith('https://') ||
      value.contains('://');

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'value': value,
      };

  factory CustomShortcut.fromJson(Map<String, dynamic> json) => CustomShortcut(
        id: json['id'] as String,
        title: json['title'] as String,
        value: json['value'] as String,
      );
}

class PrepItem {
  PrepItem({
    required this.id,
    required this.title,
    this.isDone = false,
  });

  final String id;
  final String title;
  bool isDone;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'isDone': isDone,
      };

  factory PrepItem.fromJson(Map<String, dynamic> json) => PrepItem(
        id: json['id'] as String,
        title: json['title'] as String,
        isDone: (json['isDone'] as bool?) ?? false,
      );
}

class IdeaNote {
  IdeaNote({
    required this.id,
    required this.title,
    required this.body,
    required this.tag,
  });

  final String id;
  final String title;
  final String body;
  final String tag;

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'tag': tag,
      };

  factory IdeaNote.fromJson(Map<String, dynamic> json) => IdeaNote(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        tag: (json['tag'] as String?) ?? 'فكرة',
      );
}

class AppData extends ChangeNotifier {
  AppData() {
    _seedDefaults();
  }

  final List<TimelineEvent> customEvents = [];
  final List<CustomShortcut> customShortcuts = [];
  final List<PrepItem> prepItems = [];
  final List<IdeaNote> ideas = [];
  final Set<String> enabledAlerts = {'at_drop', 'minus_30'};

  String? _filePath;
  bool _loaded = false;

  static List<TimelineEvent> get builtInEvents => [
        TimelineEvent(
          id: 'ev_announce',
          title: 'إعلان الموعد الرسمي',
          detail:
              'أعلن Jordy (${DropConfig.developerHandle}) عن النزول ليوم الكريسماس وضبط الموعد على 12:00 منتصف الليل بتوقيت نيوزيلندا.',
          timeLabel: 'الأربعاء 23 ديسمبر • 8:50 ص (السعودية)',
          timeUtc: DateTime.utc(2026, 12, 23, 5, 50),
        ),
        TimelineEvent(
          id: 'ev_site',
          title: 'إطلاق صفحة العدّ التنازلي',
          detail:
              'تفعيل صفحة nvzard.github.io/jordyjb لمتابعة الوقت المتبقي بشكل مباشر مع ربط تغريدة الإعلان.',
          timeLabel: 'الأربعاء 23 ديسمبر • 2026',
          timeUtc: DateTime.utc(2026, 12, 23, 9, 0),
        ),
        TimelineEvent(
          id: 'ev_minus_60',
          title: 'تذكير: باقي ساعة واحدة',
          detail:
              'تأكد من البطارية والنسخة الاحتياطية وتابع الحساب الرسمي فقط.',
          timeLabel: 'الخميس 24 ديسمبر • 1:00 ظهراً (السعودية)',
          timeUtc: DateTime.utc(2026, 12, 24, 10, 0),
        ),
        TimelineEvent(
          id: 'ev_minus_30',
          title: 'تذكير: باقي 30 دقيقة',
          detail:
              'اقفل التطبيقات غير الضرورية واستعد لمتابعة التحديث الرسمي لحظة بلحظة.',
          timeLabel: 'الخميس 24 ديسمبر • 1:30 ظهراً (السعودية)',
          timeUtc: DateTime.utc(2026, 12, 24, 10, 30),
        ),
        TimelineEvent(
          id: 'ev_drop',
          title: 'موعد النزول المتوقع',
          detail:
              '12:00 AM Dec 25 NZDT • الموافق 2:00 ظهراً بتوقيت السعودية (UTC+3).',
          timeLabel: 'الخميس 24 ديسمبر • 2:00 ظهراً (السعودية)',
          timeUtc: DropConfig.targetUtc,
          isMajor: true,
        ),
      ];

  void _seedDefaults() {
    prepItems
      ..clear()
      ..addAll([
        PrepItem(
          id: 'prep_1',
          title: 'أخذ نسخة احتياطية كاملة (Backup) من بيانات الجهاز',
        ),
        PrepItem(
          id: 'prep_2',
          title: 'التأكد أن البطارية مشحونة فوق 70%',
        ),
        PrepItem(
          id: 'prep_3',
          title: 'التأكد من وجود مساحة تخزين فاضية كافية',
        ),
        PrepItem(
          id: 'prep_4',
          title: 'متابعة حساب المطور الرسمي فقط وتجنب الروابط المزيفة',
        ),
        PrepItem(
          id: 'prep_5',
          title: 'قراءة التعليمات وتوافق الإصدار قبل أي خطوة',
        ),
      ]);

    ideas
      ..clear()
      ..addAll([
        IdeaNote(
          id: 'idea_1',
          title: 'اختصار سريع على الشاشة الرئيسية',
          body:
              'من تطبيق "الاختصارات" أضف إجراء "فتح URL" بالرابط nvzard.github.io/jordyjb ثم أضفه للشاشة الرئيسية لتصل للعدّاد بلمسة واحدة.',
          tag: 'اختصار',
        ),
        IdeaNote(
          id: 'idea_2',
          title: 'منبّه احتياطي في الساعة',
          body:
              'لو تبي أمان مضاعف بجانب إشعارات التطبيق، اضبط منبّه على الساعة 1:55 ظهراً بتوقيت السعودية قبل الموعد بـ 5 دقائق.',
          tag: 'تذكير',
        ),
        IdeaNote(
          id: 'idea_3',
          title: 'لا تستعجل أول دقيقة',
          body:
              'عادةً أول ما ينزل أي إصدار يصير ضغط وتحديثات سريعة؛ انتظر دقائق وتأكد من انطباعات الناس والرابط الرسمي قبل التجربة.',
          tag: 'نصيحة',
        ),
      ]);
  }

  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final dir = await NativeBridge.getDocumentsDir();
      if (dir == null || dir.isEmpty) return;
      _filePath = '$dir/jordy_drop_state.json';
      final file = File(_filePath!);
      if (!await file.exists()) return;

      final content = await file.readAsString();
      final json = jsonDecode(content) as Map<String, dynamic>;

      if (json['customEvents'] is List) {
        customEvents
          ..clear()
          ..addAll(
            (json['customEvents'] as List)
                .map((e) => TimelineEvent.fromJson(e as Map<String, dynamic>)),
          );
      }
      if (json['customShortcuts'] is List) {
        customShortcuts
          ..clear()
          ..addAll(
            (json['customShortcuts'] as List)
                .map((e) => CustomShortcut.fromJson(e as Map<String, dynamic>)),
          );
      }
      if (json['prepItems'] is List) {
        prepItems
          ..clear()
          ..addAll(
            (json['prepItems'] as List)
                .map((e) => PrepItem.fromJson(e as Map<String, dynamic>)),
          );
      }
      if (json['ideas'] is List) {
        ideas
          ..clear()
          ..addAll(
            (json['ideas'] as List)
                .map((e) => IdeaNote.fromJson(e as Map<String, dynamic>)),
          );
      }
      if (json['enabledAlerts'] is List) {
        enabledAlerts
          ..clear()
          ..addAll((json['enabledAlerts'] as List).cast<String>());
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> save() async {
    notifyListeners();
    if (_filePath == null) return;
    try {
      final file = File(_filePath!);
      final payload = jsonEncode({
        'customEvents': customEvents.map((e) => e.toJson()).toList(),
        'customShortcuts': customShortcuts.map((e) => e.toJson()).toList(),
        'prepItems': prepItems.map((e) => e.toJson()).toList(),
        'ideas': ideas.map((e) => e.toJson()).toList(),
        'enabledAlerts': enabledAlerts.toList(),
      });
      await file.writeAsString(payload);
    } catch (_) {}
  }
}

// ---------------------------------------------------------------------------
// Root App & Midnight Festive Theme
// ---------------------------------------------------------------------------

class JordyDropApp extends StatefulWidget {
  const JordyDropApp({super.key});

  @override
  State<JordyDropApp> createState() => _JordyDropAppState();
}

class _JordyDropAppState extends State<JordyDropApp> {
  final AppData _data = AppData();

  @override
  void initState() {
    super.initState();
    _data.load();
  }

  @override
  void dispose() {
    _data.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFF070B12);
    const surface = Color(0xFF101723);
    const gold = Color(0xFFFFD166);
    const emerald = Color(0xFF2ED573);
    const red = Color(0xFFFF5E6C);

    final scheme = ColorScheme.dark(
      primary: gold,
      onPrimary: const Color(0xFF1A1405),
      secondary: emerald,
      onSecondary: const Color(0xFF062111),
      tertiary: red,
      surface: surface,
      onSurface: const Color(0xFFF6F2EA),
      onSurfaceVariant: const Color(0xFFA6B0C2),
      outlineVariant: const Color(0xFF233044),
      error: red,
    );

    return MaterialApp(
      title: 'عدّاد النزول',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: Color(0xFFF6F2EA),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: surface.withAlpha(225),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withAlpha(20)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF0B111C).withAlpha(242),
          indicatorColor: gold.withAlpha(42),
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              color: selected ? gold : const Color(0xFF9AA5B8),
            );
          }),
          iconTheme: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return IconThemeData(
              color: selected ? gold : const Color(0xFF9AA5B8),
            );
          }),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: DropHomeShell(data: _data),
    );
  }
}

// ---------------------------------------------------------------------------
// Home Shell with Ambient Snow Canvas & Bottom Navigation
// ---------------------------------------------------------------------------

class DropHomeShell extends StatefulWidget {
  const DropHomeShell({super.key, required this.data});

  final AppData data;

  @override
  State<DropHomeShell> createState() => _DropHomeShellState();
}

class _DropHomeShellState extends State<DropHomeShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  bool _previewDone = false;
  late Timer _ticker;
  late DateTime _nowUtc;
  late final AnimationController _snowController;

  static const _titles = [
    'عدّاد النزول',
    'الجدول الزمني',
    'التذكير والاختصارات',
    'الأفكار والتجهيز',
  ];

  static const _subtitles = [
    'توقيت Jordy الرسمي • بتوقيت السعودية',
    'وش صار ووش باقي خطوة بخطوة',
    'إشعارات آيفون + اختصارات سريعة',
    'قائمة تجهيز ذكية وملاحظاتك',
  ];

  @override
  void initState() {
    super.initState();
    _nowUtc = DateTime.now().toUtc();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _nowUtc = DateTime.now().toUtc());
      }
    });
    _snowController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _ticker.cancel();
    _snowController.dispose();
    super.dispose();
  }

  bool get _isDropped =>
      _previewDone || !_nowUtc.isBefore(DropConfig.targetUtc);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _titles[_index],
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 21),
            ),
            Text(
              _subtitles[_index],
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: IconButton.filledTonal(
              tooltip: 'مشاركة الوقت المتبقي',
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withAlpha(18),
                foregroundColor: scheme.primary,
              ),
              onPressed: () => _copyShareSummary(context, _nowUtc),
              icon: const Icon(Icons.share_rounded, size: 20),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // Atmospheric radial backdrop
          Positioned.fill(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 600),
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0, -0.55),
                  radius: 1.15,
                  colors: _isDropped
                      ? const [
                          Color(0xFF2B220A),
                          Color(0xFF0E1F19),
                          Color(0xFF070B12),
                        ]
                      : const [
                          Color(0xFF14212D),
                          Color(0xFF0C121D),
                          Color(0xFF070B12),
                        ],
                ),
              ),
            ),
          ),
          // Soft animated snow / gold sparkle canvas
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _snowController,
                builder: (context, _) {
                  return CustomPaint(
                    painter: _SnowPainter(
                      progress: _snowController.value,
                      celebrate: _isDropped,
                    ),
                  );
                },
              ),
            ),
          ),
          // Subtle top festive string lights
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 28,
            child: IgnorePointer(
              child: CustomPaint(painter: _LightsPainter()),
            ),
          ),
          // Main page content
          SafeArea(
            child: AnimatedBuilder(
              animation: widget.data,
              builder: (context, _) {
                return IndexedStack(
                  index: _index,
                  children: [
                    CountdownPage(
                      nowUtc: _nowUtc,
                      previewDone: _previewDone,
                      onTogglePreviewDone: () {
                        HapticFeedback.mediumImpact();
                        setState(() => _previewDone = !_previewDone);
                      },
                      onGoToAlerts: () {
                        HapticFeedback.selectionClick();
                        setState(() => _index = 2);
                      },
                      onCopyShare: () => _copyShareSummary(context, _nowUtc),
                    ),
                    TimelinePage(data: widget.data, nowUtc: _nowUtc),
                    ShortcutsAlertsPage(data: widget.data, nowUtc: _nowUtc),
                    IdeasPrepPage(data: widget.data),
                  ],
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (idx) {
          HapticFeedback.selectionClick();
          setState(() => _index = idx);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer_rounded),
            label: 'العدّاد',
          ),
          NavigationDestination(
            icon: Icon(Icons.timeline_outlined),
            selectedIcon: Icon(Icons.timeline_rounded),
            label: 'الجدول',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_active_outlined),
            selectedIcon: Icon(Icons.notifications_active_rounded),
            label: 'التذكير',
          ),
          NavigationDestination(
            icon: Icon(Icons.lightbulb_outline_rounded),
            selectedIcon: Icon(Icons.lightbulb_rounded),
            label: 'الأفكار',
          ),
        ],
      ),
    );
  }
}

void _showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
}

Future<void> _copyText(BuildContext context, String text, String msg) async {
  HapticFeedback.lightImpact();
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    _showSnack(context, msg);
  }
}

Future<void> _openExternal(
  BuildContext context,
  String url, {
  String? fallbackCopyText,
}) async {
  HapticFeedback.lightImpact();
  final opened = await NativeBridge.openUrl(url);
  if (!opened && context.mounted) {
    await Clipboard.setData(ClipboardData(text: fallbackCopyText ?? url));
    if (context.mounted) {
      _showSnack(context, 'تعذّر فتح الرابط مباشرة — تم نسخه للحافظة');
    }
  }
}

Future<void> _copyShareSummary(BuildContext context, DateTime nowUtc) async {
  final remaining = DropConfig.targetUtc.difference(nowUtc);
  final summary = remaining.isNegative
      ? 'حان موعد النزول (Jordy / ${DropConfig.developerHandle})!\nالرابط الرسمي: ${DropConfig.countdownUrl}'
      : 'باقي على موعد النزول (Jordy): '
          '${remaining.inHours} ساعة و ${remaining.inMinutes.remainder(60)} دقيقة.\n'
          'الموعد بتوقيت السعودية: الخميس 24 ديسمبر الساعة 2:00 ظهراً.\n'
          'صفحة العدّاد: ${DropConfig.countdownUrl}';
  await _copyText(context, summary, 'تم نسخ ملخص العدّاد للمشاركة');
}

String _pad2(int n) => n.toString().padLeft(2, '0');

// ---------------------------------------------------------------------------
// Tab 1: Live Countdown Hero
// ---------------------------------------------------------------------------

class CountdownPage extends StatelessWidget {
  const CountdownPage({
    super.key,
    required this.nowUtc,
    required this.previewDone,
    required this.onTogglePreviewDone,
    required this.onGoToAlerts,
    required this.onCopyShare,
  });

  final DateTime nowUtc;
  final bool previewDone;
  final VoidCallback onTogglePreviewDone;
  final VoidCallback onGoToAlerts;
  final VoidCallback onCopyShare;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rawDiff = DropConfig.targetUtc.difference(nowUtc);
    final isDropped = previewDone || rawDiff.isNegative || rawDiff == Duration.zero;
    final displayDuration = previewDone
        ? Duration.zero
        : (rawDiff.isNegative ? nowUtc.difference(DropConfig.targetUtc) : rawDiff);

    final hours = displayDuration.inHours;
    final minutes = displayDuration.inMinutes.remainder(60);
    final seconds = displayDuration.inSeconds.remainder(60);

    final totalWindow =
        DropConfig.targetUtc.difference(DropConfig.startUtc).inSeconds;
    final elapsedSeconds = nowUtc.difference(DropConfig.startUtc).inSeconds;
    final progress = isDropped
        ? 1.0
        : (elapsedSeconds / totalWindow).clamp(0.0, 1.0);

    final badgeText = isDropped
        ? (previewDone ? 'معاينة لحظة النزول 🎉' : 'حان الوقت! نزل الموعد 🎉')
        : (rawDiff.inMinutes < 120
            ? 'قرّب ينزل — أقل من ساعتين 🔥'
            : 'العدّ التنازلي مباشر • 12AM NZDT');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Eyebrow pill
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                color: (isDropped ? scheme.secondary : scheme.primary)
                    .withAlpha(28),
                border: Border.all(
                  color: (isDropped ? scheme.secondary : scheme.primary)
                      .withAlpha(110),
                ),
              ),
              child: Text(
                badgeText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: isDropped ? scheme.secondary : scheme.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),

          // Main Glowing Countdown Card
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: isDropped
                    ? const [Color(0xFF1F2A16), Color(0xFF10191C)]
                    : const [Color(0xFF152234), Color(0xFF0C131F)],
              ),
              border: Border.all(
                color: (isDropped ? scheme.secondary : scheme.primary)
                    .withAlpha(95),
              ),
              boxShadow: [
                BoxShadow(
                  color: (isDropped ? scheme.secondary : scheme.primary)
                      .withAlpha(38),
                  blurRadius: 34,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  isDropped
                      ? (previewDone ? 'كذا يطلع شكل التطبيق وقت النزول' : 'الوقت منذ الموعد')
                      : 'الوقت المتبقي على النزول',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _TimeBox(
                        value: _pad2(hours),
                        label: 'ساعة',
                        accent: isDropped ? scheme.secondary : scheme.primary,
                      ),
                      _TimeColon(color: scheme.tertiary),
                      _TimeBox(
                        value: _pad2(minutes),
                        label: 'دقيقة',
                        accent: isDropped ? scheme.secondary : scheme.primary,
                      ),
                      _TimeColon(color: scheme.tertiary),
                      _TimeBox(
                        value: _pad2(seconds),
                        label: 'ثانية',
                        accent: isDropped ? scheme.secondary : scheme.primary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                // Progress Bar
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'نسبة التقدّم منذ الإعلان',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '${(progress * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: isDropped ? scheme.secondary : scheme.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: Colors.white.withAlpha(20),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isDropped ? scheme.secondary : scheme.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'الموعد بتوقيت السعودية: الخميس 24 ديسمبر • 2:00 ظهراً',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurface.withAlpha(220),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Quick action buttons
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onGoToAlerts,
                  icon: const Icon(Icons.notifications_active_rounded, size: 18),
                  label: const Text('ضبط التذكير'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _openExternal(context, DropConfig.countdownUrl),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('فتح العدّاد'),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextButton.icon(
                  onPressed: onTogglePreviewDone,
                  icon: Icon(
                    previewDone
                        ? Icons.restore_rounded
                        : Icons.celebration_rounded,
                    size: 18,
                  ),
                  label: Text(
                    previewDone
                        ? 'الرجوع للعدّ التنازلي'
                        : 'معاينة شكل لحظة النزول',
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onCopyShare,
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('نسخ'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Timezone comparison card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.public_rounded, color: scheme.primary, size: 20),
                      const SizedBox(width: 8),
                      const Text(
                        'موعد النزول حسب المناطق الزمنية',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _TzRow(
                    flag: '🇸🇦',
                    label: 'السعودية (AST)',
                    time: 'الخميس 24 ديسمبر • 2:00 ظهراً',
                    highlight: true,
                  ),
                  const _TzRow(
                    flag: '🇦🇪',
                    label: 'الإمارات / عُمان',
                    time: 'الخميس 24 ديسمبر • 3:00 عصراً',
                  ),
                  const _TzRow(
                    flag: '🇪🇬',
                    label: 'مصر',
                    time: 'الخميس 24 ديسمبر • 1:00 ظهراً',
                  ),
                  const _TzRow(
                    flag: '🇳🇿',
                    label: 'نيوزيلندا (NZDT)',
                    time: 'الجمعة 25 ديسمبر • 12:00 ص',
                  ),
                  const _TzRow(
                    flag: '🌐',
                    label: 'التوقيت العالمي (UTC)',
                    time: 'الخميس 24 ديسمبر • 11:00 ص',
                    isLast: true,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Official source card
          Card(
            child: ListTile(
              onTap: () => _openExternal(context, DropConfig.announcementUrl),
              leading: CircleAvatar(
                backgroundColor: scheme.primary.withAlpha(32),
                foregroundColor: scheme.primary,
                child: const Icon(Icons.verified_rounded),
              ),
              title: const Text(
                'المصدر الرسمي للتوقيت',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              subtitle: Text(
                'تغريدة Jordy (${DropConfig.developerHandle}) • اضغط لفتحها',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeBox extends StatelessWidget {
  const _TimeBox({
    required this.value,
    required this.label,
    required this.accent,
  });

  final String value;
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 86,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withAlpha(90),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withAlpha(70)),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              height: 1.0,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeColon extends StatelessWidget {
  const _TimeColon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        ':',
        style: TextStyle(
          fontSize: 34,
          fontWeight: FontWeight.w900,
          color: color,
        ),
      ),
    );
  }
}

class _TzRow extends StatelessWidget {
  const _TzRow({
    required this.flag,
    required this.label,
    required this.time,
    this.highlight = false,
    this.isLast = false,
  });

  final String flag;
  final String label;
  final String time;
  final bool highlight;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : Border(bottom: BorderSide(color: Colors.white.withAlpha(16))),
      ),
      child: Row(
        children: [
          Text(flag, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                color: highlight ? scheme.primary : scheme.onSurface,
              ),
            ),
          ),
          Text(
            time,
            style: TextStyle(
              fontSize: 12,
              fontWeight: highlight ? FontWeight.w800 : FontWeight.w500,
              color: highlight ? scheme.primary : scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Timeline (وش صار + إضافة تحديثاتك)
// ---------------------------------------------------------------------------

class TimelinePage extends StatelessWidget {
  const TimelinePage({
    super.key,
    required this.data,
    required this.nowUtc,
  });

  final AppData data;
  final DateTime nowUtc;

  Future<void> _showAddEventSheet(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final detailCtrl = TextEditingController();
    final timeCtrl = TextEditingController(
      text: 'الآن • ${_pad2(DateTime.now().hour)}:${_pad2(DateTime.now().minute)}',
    );

    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF101723),
      builder: (context) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            6,
            18,
            MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إضافة تحديث جديد للجدول',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'عنوان الحدث أو الخبر',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: detailCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'التفاصيل (اختياري)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: timeCtrl,
                decoration: const InputDecoration(
                  labelText: 'الوقت',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  if (titleCtrl.text.trim().isEmpty) return;
                  data.customEvents.insert(
                    0,
                    TimelineEvent(
                      id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
                      title: titleCtrl.text.trim(),
                      detail: detailCtrl.text.trim().isEmpty
                          ? 'تحديث مضاف منك'
                          : detailCtrl.text.trim(),
                      timeLabel: timeCtrl.text.trim(),
                      timeUtc: DateTime.now().toUtc(),
                      isCustom: true,
                    ),
                  );
                  data.save();
                  Navigator.pop(context, true);
                },
                icon: const Icon(Icons.add_rounded),
                label: const Text('حفظ في الجدول'),
              ),
            ],
          ),
        );
      },
    );

    if (added == true && context.mounted) {
      _showSnack(context, 'تمت إضافة التحديث للجدول الزمني');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final allEvents = [...data.customEvents, ...AppData.builtInEvents];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${allEvents.length} محطة في الجدول الزمني',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showAddEventSheet(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة تحديث'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
            itemCount: allEvents.length,
            itemBuilder: (context, index) {
              final ev = allEvents[index];
              final isPast = ev.timeUtc != null && !ev.timeUtc!.isAfter(nowUtc);
              final dotColor = ev.isMajor
                  ? scheme.primary
                  : (ev.isCustom
                      ? const Color(0xFF60A5FA)
                      : (isPast ? scheme.secondary : scheme.onSurfaceVariant));

              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Rail & dot
                    SizedBox(
                      width: 28,
                      child: Column(
                        children: [
                          Container(
                            margin: const EdgeInsets.only(top: 14),
                            width: ev.isMajor ? 16 : 12,
                            height: ev.isMajor ? 16 : 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: dotColor,
                              boxShadow: [
                                BoxShadow(
                                  color: dotColor.withAlpha(110),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                          ),
                          if (index < allEvents.length - 1)
                            Expanded(
                              child: Container(
                                width: 2,
                                color: Colors.white.withAlpha(24),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          color: ev.isMajor
                              ? scheme.primary.withAlpha(26)
                              : null,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        ev.title,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                          color: ev.isMajor
                                              ? scheme.primary
                                              : scheme.onSurface,
                                        ),
                                      ),
                                    ),
                                    if (ev.isCustom)
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        tooltip: 'حذف',
                                        onPressed: () {
                                          data.customEvents.removeWhere(
                                            (x) => x.id == ev.id,
                                          );
                                          data.save();
                                        },
                                        icon: Icon(
                                          Icons.delete_outline_rounded,
                                          color: scheme.error,
                                          size: 18,
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          color: dotColor.withAlpha(32),
                                        ),
                                        child: Text(
                                          isPast ? 'تم' : 'قادم',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: dotColor,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  ev.timeLabel,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: dotColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  ev.detail,
                                  style: TextStyle(
                                    fontSize: 12.8,
                                    color: scheme.onSurfaceVariant,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 3: Alerts & Shortcuts (تذكير + اختصارات سريعة)
// ---------------------------------------------------------------------------

class _AlertSpec {
  const _AlertSpec({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.offsetBefore,
  });

  final String id;
  final String label;
  final String subtitle;
  final Duration offsetBefore;
}

class ShortcutsAlertsPage extends StatelessWidget {
  const ShortcutsAlertsPage({
    super.key,
    required this.data,
    required this.nowUtc,
  });

  final AppData data;
  final DateTime nowUtc;

  static const _alerts = [
    _AlertSpec(
      id: 'at_drop',
      label: 'لحظة النزول (2:00 ظهراً)',
      subtitle: 'إشعار فوري عند وصول العدّاد للصفر',
      offsetBefore: Duration.zero,
    ),
    _AlertSpec(
      id: 'minus_5',
      label: 'قبل 5 دقائق (1:55 ظهراً)',
      subtitle: 'تجهيز نهائي قبل الموعد مباشرة',
      offsetBefore: Duration(minutes: 5),
    ),
    _AlertSpec(
      id: 'minus_30',
      label: 'قبل 30 دقيقة (1:30 ظهراً)',
      subtitle: 'فرصة لتفحص النسخة الاحتياطية والبطارية',
      offsetBefore: Duration(minutes: 30),
    ),
    _AlertSpec(
      id: 'minus_60',
      label: 'قبل ساعة (1:00 ظهراً)',
      subtitle: 'تذكير مبكر بأن الموعد قريب',
      offsetBefore: Duration(hours: 1),
    ),
  ];

  Future<void> _toggleAlert(
    BuildContext context,
    _AlertSpec spec,
    bool enable,
  ) async {
    HapticFeedback.selectionClick();
    if (!enable) {
      data.enabledAlerts.remove(spec.id);
      await NativeBridge.cancelNotification(spec.id);
      await data.save();
      return;
    }

    final granted = await NativeBridge.requestNotificationPermission();
    final fireAt = DropConfig.targetUtc.subtract(spec.offsetBefore);
    final delaySeconds = fireAt.difference(DateTime.now().toUtc()).inSeconds;

    if (delaySeconds <= 0) {
      if (context.mounted) {
        _showSnack(context, 'هذا التوقيت مضى بالفعل');
      }
      return;
    }

    data.enabledAlerts.add(spec.id);
    await data.save();

    if (granted) {
      final ok = await NativeBridge.scheduleNotification(
        id: spec.id,
        title: 'عدّاد النزول — Jordy',
        body: spec.offsetBefore == Duration.zero
            ? 'حان الموعد المتوقع للنزول! تحقق من الحساب الرسمي.'
            : 'باقي ${spec.offsetBefore.inMinutes} دقيقة على موعد النزول المتوقع.',
        delaySeconds: delaySeconds.toDouble(),
      );
      if (context.mounted) {
        _showSnack(
          context,
          ok ? 'تم تفعيل وجدولة الإشعار على جهازك' : 'حُفظ التفضيل داخل التطبيق',
        );
      }
    } else if (context.mounted) {
      _showSnack(
        context,
        'اسمح بالإشعارات من إعدادات الآيفون ليصلك التنبيه فعلياً',
      );
    }
  }

  Future<void> _testNotification(BuildContext context) async {
    HapticFeedback.mediumImpact();
    final granted = await NativeBridge.requestNotificationPermission();
    if (!granted) {
      if (context.mounted) {
        _showSnack(context, 'فعّل إذن الإشعارات أولاً أو جرّبه على الآيفون');
      }
      return;
    }
    final ok = await NativeBridge.scheduleNotification(
      id: 'test_alert',
      title: 'تجربة تنبيه — عدّاد النزول',
      body: 'ممتاز! التنبيهات شغالة على جهازك وراح توصلك وقت النزول.',
      delaySeconds: 5,
    );
    if (context.mounted) {
      _showSnack(
        context,
        ok ? 'راح يوصلك إشعار تجريبي بعد 5 ثوانٍ' : 'تعذّر جدولة الإشعار',
      );
    }
  }

  Future<void> _showAddShortcutSheet(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final valueCtrl = TextEditingController();

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF101723),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          6,
          18,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'إضافة اختصار مخصص',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(
                labelText: 'اسم الاختصار (مثلاً: قناة التحديثات)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueCtrl,
              decoration: const InputDecoration(
                labelText: 'الرابط أو النص للنسخ',
                hintText: 'https://...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty ||
                    valueCtrl.text.trim().isEmpty) {
                  return;
                }
                data.customShortcuts.insert(
                  0,
                  CustomShortcut(
                    id: 'sc_${DateTime.now().microsecondsSinceEpoch}',
                    title: titleCtrl.text.trim(),
                    value: valueCtrl.text.trim(),
                  ),
                );
                data.save();
                Navigator.pop(context, true);
              },
              icon: const Icon(Icons.add_link_rounded),
              label: const Text('حفظ الاختصار'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && context.mounted) {
      _showSnack(context, 'تمت إضافة الاختصار لقائمتك');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Real Notification Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.notifications_active_rounded,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Text(
                        'تنبيهات الآيفون التلقائية',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'فعّل التنبيهات التي تناسبك عشان يصلك إشعار مباشر بدون ما تنسى الموعد.',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._alerts.map((a) {
                    final enabled = data.enabledAlerts.contains(a.id);
                    return SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        a.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                      subtitle: Text(
                        a.subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      value: enabled,
                      onChanged: (v) => _toggleAlert(context, a, v),
                    );
                  }),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () => _testNotification(context),
                      icon: const Icon(Icons.bolt_rounded, size: 19),
                      label: const Text('اختبار إشعار على آيفونك (بعد 5 ثوانٍ)'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Built-in Quick Shortcuts
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.bolt_rounded, color: scheme.secondary),
                      const SizedBox(width: 8),
                      const Text(
                        'اختصارات سريعة جاهزة',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _ShortcutTile(
                    icon: Icons.apple_rounded,
                    color: scheme.primary,
                    title: 'إضافة اختصار في تطبيق "الاختصارات"',
                    subtitle: 'ينسخ رابط العدّاد ويفتح تطبيق الاختصارات فوراً',
                    onTap: () async {
                      await _copyText(
                        context,
                        DropConfig.countdownUrl,
                        'تم نسخ الرابط — اختر "فتح URL" داخل الاختصارات',
                      );
                      await NativeBridge.openUrl('shortcuts://');
                    },
                  ),
                  _ShortcutTile(
                    icon: Icons.calendar_month_rounded,
                    color: scheme.secondary,
                    title: 'إضافة الموعد في التقويم',
                    subtitle: 'ينسخ تفاصيل الموعد ويفتح تقويم الآيفون',
                    onTap: () async {
                      await _copyText(
                        context,
                        'موعد نزول Jordy — الخميس 24 ديسمبر 2026 الساعة 2:00 ظهراً بتوقيت السعودية\n${DropConfig.countdownUrl}',
                        'تم نسخ تفاصيل الموعد للتقويم',
                      );
                      await NativeBridge.openUrl('calshow:');
                    },
                  ),
                  _ShortcutTile(
                    icon: Icons.public_rounded,
                    color: const Color(0xFF60A5FA),
                    title: 'فتح صفحة العدّاد الأصلية',
                    subtitle: 'nvzard.github.io/jordyjb',
                    onTap: () =>
                        _openExternal(context, DropConfig.countdownUrl),
                  ),
                  _ShortcutTile(
                    icon: Icons.alternate_email_rounded,
                    color: scheme.tertiary,
                    title: 'تغريدة الإعلان الرسمية (X)',
                    subtitle: 'حساب ${DropConfig.developerHandle}',
                    isLast: true,
                    onTap: () =>
                        _openExternal(context, DropConfig.announcementUrl),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Custom User Shortcuts
          Row(
            children: [
              const Expanded(
                child: Text(
                  'اختصاراتك المخصصة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              TextButton.icon(
                onPressed: () => _showAddShortcutSheet(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة اختصار'),
              ),
            ],
          ),
          if (data.customShortcuts.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'تقدر تضيف روابطك أو نصوصك المتكررة هنا وتفتحها بضغطة واحدة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            ...data.customShortcuts.map(
              (sc) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  onTap: () => sc.isUrl
                      ? _openExternal(context, sc.value)
                      : _copyText(context, sc.value, 'تم نسخ "${sc.title}"'),
                  leading: Icon(
                    sc.isUrl ? Icons.link_rounded : Icons.content_copy_rounded,
                    color: scheme.primary,
                  ),
                  title: Text(
                    sc.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    sc.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: IconButton(
                    tooltip: 'حذف',
                    onPressed: () {
                      data.customShortcuts.removeWhere((x) => x.id == sc.id);
                      data.save();
                    },
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: scheme.error,
                      size: 19,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ShortcutTile extends StatelessWidget {
  const _ShortcutTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.isLast = false,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: color.withAlpha(32),
            foregroundColor: color,
            child: Icon(icon, size: 20),
          ),
          title: Text(
            title,
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
          trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
        ),
        if (!isLast) Divider(color: Colors.white.withAlpha(16), height: 1),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 4: Ideas & Pre-Release Prep Checklist
// ---------------------------------------------------------------------------

class IdeasPrepPage extends StatelessWidget {
  const IdeasPrepPage({super.key, required this.data});

  final AppData data;

  Future<void> _showAddPrepSheet(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF101723),
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          6,
          18,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'إضافة خطوة تجهيز',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'اكتب الخطوة...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                data.prepItems.add(
                  PrepItem(
                    id: 'prep_${DateTime.now().microsecondsSinceEpoch}',
                    title: ctrl.text.trim(),
                  ),
                );
                data.save();
                Navigator.pop(context, true);
              },
              icon: const Icon(Icons.add_task_rounded),
              label: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && context.mounted) {
      _showSnack(context, 'تمت إضافة الخطوة');
    }
  }

  Future<void> _showAddIdeaSheet(BuildContext context) async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String selectedTag = 'فكرة';

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFF101723),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            6,
            18,
            MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'إضافة فكرة أو ملاحظة جديدة',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'العنوان',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'التفاصيل',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: ['فكرة', 'اختصار', 'تذكير', 'نصيحة'].map((tag) {
                  return ChoiceChip(
                    label: Text(tag),
                    selected: selectedTag == tag,
                    showCheckmark: false,
                    onSelected: (_) => setModalState(() => selectedTag = tag),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  if (titleCtrl.text.trim().isEmpty) return;
                  data.ideas.insert(
                    0,
                    IdeaNote(
                      id: 'idea_${DateTime.now().microsecondsSinceEpoch}',
                      title: titleCtrl.text.trim(),
                      body: bodyCtrl.text.trim(),
                      tag: selectedTag,
                    ),
                  );
                  data.save();
                  Navigator.pop(context, true);
                },
                icon: const Icon(Icons.lightbulb_rounded),
                label: const Text('حفظ الفكرة'),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok == true && context.mounted) {
      _showSnack(context, 'تم حفظ فكرتك');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final doneCount = data.prepItems.where((e) => e.isDone).length;
    final total = data.prepItems.length;
    final ratio = total == 0 ? 0.0 : doneCount / total;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Checklist Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.checklist_rounded, color: scheme.secondary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'قائمة التجهيز قبل النزول',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                      Text(
                        '$doneCount/$total',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: scheme.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 7,
                      backgroundColor: Colors.white.withAlpha(20),
                      valueColor:
                          AlwaysStoppedAnimation<Color>(scheme.secondary),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...data.prepItems.map(
                    (item) => CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: item.isDone,
                      onChanged: (_) {
                        HapticFeedback.selectionClick();
                        item.isDone = !item.isDone;
                        data.save();
                      },
                      title: Text(
                        item.title,
                        style: TextStyle(
                          fontSize: 13.2,
                          fontWeight: FontWeight.w600,
                          decoration: item.isDone
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          color: item.isDone
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _showAddPrepSheet(context),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('إضافة خطوة'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Ideas Header
          Row(
            children: [
              const Expanded(
                child: Text(
                  'أفكار ونصائح سريعة',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _showAddIdeaSheet(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('إضافة فكرة'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...data.ideas.map(
            (idea) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: scheme.primary.withAlpha(32),
                          ),
                          child: Text(
                            idea.tag,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            idea.title,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'حذف',
                          onPressed: () {
                            data.ideas.removeWhere((x) => x.id == idea.id);
                            data.save();
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            color: scheme.onSurfaceVariant,
                            size: 18,
                          ),
                        ),
                      ],
                    ),
                    if (idea.body.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        idea.body,
                        style: TextStyle(
                          fontSize: 12.6,
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Safety reminder card
          Card(
            color: scheme.tertiary.withAlpha(24),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: scheme.tertiary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تنبيه أمان: لا تحمّل أي ملف إلا من الروابط الرسمية المعلنة من المطور (${DropConfig.developerHandle}) وتجنّب الروابط العشوائية.',
                      style: TextStyle(
                        fontSize: 12.2,
                        height: 1.45,
                        color: scheme.onSurface.withAlpha(235),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Ambient Snow & Festive Top Lights Painters
// ---------------------------------------------------------------------------

class _SnowPainter extends CustomPainter {
  _SnowPainter({required this.progress, required this.celebrate});

  final double progress;
  final bool celebrate;

  static final List<_Flake> _flakes = List.generate(38, (i) {
    final r = math.Random(i * 97 + 13);
    return _Flake(
      x: r.nextDouble(),
      y: r.nextDouble(),
      speed: 0.45 + r.nextDouble() * 0.9,
      radius: 0.9 + r.nextDouble() * 2.1,
      drift: 0.01 + r.nextDouble() * 0.025,
      phase: r.nextDouble() * math.pi * 2,
      gold: i % 5 == 0,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (final f in _flakes) {
      final yNorm = (f.y + progress * f.speed) % 1.0;
      final xNorm =
          (f.x + math.sin(progress * math.pi * 2 + f.phase) * f.drift) % 1.0;
      final isGold = f.gold || celebrate;
      paint.color = isGold
          ? const Color(0xFFFFE094).withAlpha(celebrate ? 130 : 85)
          : const Color(0xFFE8F3FF).withAlpha(70);
      canvas.drawCircle(
        Offset(xNorm * size.width, yNorm * size.height),
        f.radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SnowPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.celebrate != celebrate;
}

class _Flake {
  const _Flake({
    required this.x,
    required this.y,
    required this.speed,
    required this.radius,
    required this.drift,
    required this.phase,
    required this.gold,
  });

  final double x;
  final double y;
  final double speed;
  final double radius;
  final double drift;
  final double phase;
  final bool gold;
}

class _LightsPainter extends CustomPainter {
  const _LightsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final wirePaint = Paint()
      ..color = Colors.white.withAlpha(42)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(0, 4)
      ..quadraticBezierTo(size.width * 0.5, 22, size.width, 4);
    canvas.drawPath(path, wirePaint);

    const colors = [
      Color(0xFFFF4757),
      Color(0xFFFFD166),
      Color(0xFF2ED573),
      Color(0xFFD8EEFF),
    ];

    const count = 13;
    for (var i = 0; i < count; i++) {
      final t = (i + 0.5) / count;
      final x = size.width * t;
      final y = (1 - t) * (1 - t) * 4 + 2 * (1 - t) * t * 22 + t * t * 4;
      final c = colors[i % colors.length];

      final glowPaint = Paint()
        ..color = c.withAlpha(80)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
      canvas.drawCircle(Offset(x, y + 4), 5.5, glowPaint);

      canvas.drawCircle(Offset(x, y + 4), 2.8, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
