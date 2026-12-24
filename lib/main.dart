import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TajribaApp());
}

class TajribaApp extends StatefulWidget {
  const TajribaApp({super.key});

  @override
  State<TajribaApp> createState() => _TajribaAppState();
}

class _TajribaAppState extends State<TajribaApp> {
  ThemeMode _themeMode = ThemeMode.light;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    const seedColor = Color(0xFF0F766E);
    const accentGold = Color(0xFFD97706);

    final lightScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      secondary: accentGold,
      brightness: Brightness.light,
    );

    final darkScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      secondary: const Color(0xFFFBBF24),
      brightness: Brightness.dark,
    );

    return MaterialApp(
      title: 'تجربة',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        appBarTheme: AppBarTheme(
          centerTitle: false,
          backgroundColor: const Color(0xFFF4F7F6),
          foregroundColor: lightScheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: lightScheme.outlineVariant.withAlpha(110)),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: const Color(0xFF0E1615),
        appBarTheme: AppBarTheme(
          centerTitle: false,
          backgroundColor: const Color(0xFF0E1615),
          foregroundColor: darkScheme.onSurface,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        cardTheme: CardThemeData(
          elevation: 0,
          color: const Color(0xFF162220),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: darkScheme.outlineVariant.withAlpha(90)),
          ),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: HomeShell(
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.isDarkMode,
    required this.onToggleTheme,
  });

  final bool isDarkMode;
  final VoidCallback onToggleTheme;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const _titles = [
    'السبحة الذكية',
    'مهامي اليومية',
    'تقسيم الفاتورة',
  ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _titles[_selectedIndex],
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 22),
            ),
            Text(
              'تطبيق تجربة • نسخة أندرويد',
              style: TextStyle(
                fontSize: 12,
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
              tooltip: widget.isDarkMode ? 'الوضع النهاري' : 'الوضع الليلي',
              onPressed: widget.onToggleTheme,
              icon: Icon(
                widget.isDarkMode
                    ? Icons.light_mode_rounded
                    : Icons.dark_mode_rounded,
              ),
            ),
          ),
        ],
      ),
      body: IndexedStack(
        index: _selectedIndex,
        children: const [
          TasbihPage(),
          TasksPage(),
          BillSplitterPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          HapticFeedback.selectionClick();
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded),
            label: 'السبحة',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline_rounded),
            selectedIcon: Icon(Icons.check_circle_rounded),
            label: 'المهام',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'الفاتورة',
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 1: Smart Tasbih / Counter
// ---------------------------------------------------------------------------

class TasbihPage extends StatefulWidget {
  const TasbihPage({super.key});

  @override
  State<TasbihPage> createState() => _TasbihPageState();
}

class _TasbihPageState extends State<TasbihPage> {
  static const List<String> _presets = [
    'سبحان الله',
    'الحمد لله',
    'الله أكبر',
    'أستغفر الله',
    'لا إله إلا الله',
  ];

  static const List<int?> _targets = [33, 100, null];

  final Map<String, int> _counts = {
    for (final p in _presets) p: 0,
  };

  String _selectedDhikr = _presets.first;
  int? _target = 33;
  int _totalSession = 0;
  bool _isPressed = false;

  int get _currentCount => _counts[_selectedDhikr] ?? 0;

  void _increment() {
    HapticFeedback.lightImpact();
    setState(() {
      final next = _currentCount + 1;
      _counts[_selectedDhikr] = next;
      _totalSession += 1;

      if (_target != null && next == _target) {
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('ما شاء الله! أتممت $_target من "$_selectedDhikr"'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      }
    });
  }

  Future<void> _confirmReset() async {
    if (_currentCount == 0 && _totalSession == 0) return;

    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تصفير العدّاد'),
        content: const Text('هل تريد تصفير الذكر الحالي أم تصفير الجلسة كاملة؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'current'),
            child: const Text('الحالي فقط'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'all'),
            child: const Text('الكل'),
          ),
        ],
      ),
    );

    if (action == null) return;
    HapticFeedback.selectionClick();
    setState(() {
      if (action == 'current') {
        _counts[_selectedDhikr] = 0;
      } else {
        for (final p in _presets) {
          _counts[p] = 0;
        }
        _totalSession = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final progress = _target == null
        ? 0.0
        : (_currentCount / _target!).clamp(0.0, 1.0);
    final isGoalReached = _target != null && _currentCount >= _target!;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Presets strip
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _presets.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final phrase = _presets[index];
                final selected = phrase == _selectedDhikr;
                return ChoiceChip(
                  label: Text(phrase),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedDhikr = phrase);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          // Stats card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'إجمالي الجلسة',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$_totalSession تسبيحة',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    children: _targets.map((t) {
                      final selected = _target == t;
                      return ChoiceChip(
                        label: Text(t == null ? 'مفتوح' : '$t'),
                        selected: selected,
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          setState(() => _target = t);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),

          // Selected phrase
          Text(
            _selectedDhikr,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _target == null
                ? 'اضغط في الدائرة للعد'
                : isGoalReached
                    ? 'تم الوصول للهدف — تقدر تكمل أو تصفّر'
                    : 'الهدف: $_target مرة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: isGoalReached ? scheme.secondary : scheme.onSurfaceVariant,
              fontWeight: isGoalReached ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 28),

          // Circular interactive tap button
          Center(
            child: GestureDetector(
              key: const Key('tasbih_tap_button'),
              onTapDown: (_) => setState(() => _isPressed = true),
              onTapUp: (_) {
                setState(() => _isPressed = false);
                _increment();
              },
              onTapCancel: () => setState(() => _isPressed = false),
              child: AnimatedScale(
                scale: _isPressed ? 0.94 : 1.0,
                duration: const Duration(milliseconds: 90),
                curve: Curves.easeOut,
                child: SizedBox(
                  width: 248,
                  height: 248,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 248,
                        height: 248,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          builder: (context, value, _) {
                            return CircularProgressIndicator(
                              value: _target == null ? 1.0 : value,
                              strokeWidth: 12,
                              strokeCap: StrokeCap.round,
                              backgroundColor: scheme.primaryContainer
                                  .withAlpha(140),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                isGoalReached
                                    ? scheme.secondary
                                    : scheme.primary,
                              ),
                            );
                          },
                        ),
                      ),
                      Container(
                        width: 204,
                        height: 204,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: isGoalReached
                                ? [
                                    scheme.secondary,
                                    scheme.secondary.withAlpha(210),
                                  ]
                                : [
                                    scheme.primary,
                                    scheme.primary.withAlpha(215),
                                  ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: (isGoalReached
                                      ? scheme.secondary
                                      : scheme.primary)
                                  .withAlpha(80),
                              blurRadius: 24,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$_currentCount',
                              key: const Key('tasbih_count_text'),
                              style: TextStyle(
                                fontSize: 64,
                                fontWeight: FontWeight.w900,
                                color: isGoalReached
                                    ? scheme.onSecondary
                                    : scheme.onPrimary,
                                height: 1.0,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'اضغط للتسبيح',
                              style: TextStyle(
                                fontSize: 13,
                                color: (isGoalReached
                                        ? scheme.onSecondary
                                        : scheme.onPrimary)
                                    .withAlpha(220),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),

          // Reset & quick info row
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _confirmReset,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('تصفير العدّاد'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tab 2: Daily Tasks
// ---------------------------------------------------------------------------

class _TaskItem {
  _TaskItem({
    required this.id,
    required this.title,
    this.isDone = false,
  });

  final int id;
  final String title;
  bool isDone;
}

enum _TaskFilter { all, active, done }

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  final TextEditingController _controller = TextEditingController();
  int _nextId = 4;
  _TaskFilter _filter = _TaskFilter.all;

  final List<_TaskItem> _tasks = [
    _TaskItem(id: 1, title: 'تجربة التطبيق الجديد على الجوال', isDone: true),
    _TaskItem(id: 2, title: 'مراجعة جدول اليوم'),
    _TaskItem(id: 3, title: 'شرب كوب ماء الآن'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addTask() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    setState(() {
      _tasks.insert(0, _TaskItem(id: _nextId++, title: text));
      _controller.clear();
    });
  }

  void _toggleTask(_TaskItem task) {
    HapticFeedback.selectionClick();
    setState(() => task.isDone = !task.isDone);
  }

  void _deleteTask(_TaskItem task) {
    final index = _tasks.indexOf(task);
    setState(() => _tasks.removeAt(index));

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('تم حذف "${task.title}"'),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'تراجع',
            onPressed: () {
              setState(() => _tasks.insert(index, task));
            },
          ),
        ),
      );
  }

  List<_TaskItem> get _filteredTasks {
    return switch (_filter) {
      _TaskFilter.all => _tasks,
      _TaskFilter.active => _tasks.where((t) => !t.isDone).toList(),
      _TaskFilter.done => _tasks.where((t) => t.isDone).toList(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final doneCount = _tasks.where((t) => t.isDone).length;
    final total = _tasks.length;
    final ratio = total == 0 ? 0.0 : doneCount / total;
    final filtered = _filteredTasks;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            children: [
              // Progress card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'إنجاز اليوم',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            '$doneCount من $total مكتملة',
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: scheme.primaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Input bar
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('task_input_field'),
                      controller: _controller,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _addTask(),
                      decoration: InputDecoration(
                        hintText: 'أضف مهمة جديدة...',
                        filled: true,
                        fillColor: Theme.of(context).cardTheme.color,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: scheme.outlineVariant.withAlpha(110),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(
                            color: scheme.outlineVariant.withAlpha(110),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('add_task_button'),
                    onPressed: _addTask,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 15,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Filter chips
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('الكل'),
                    selected: _filter == _TaskFilter.all,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _filter = _TaskFilter.all),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('قيد الإنجاز'),
                    selected: _filter == _TaskFilter.active,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _filter = _TaskFilter.active),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('مكتملة'),
                    selected: _filter == _TaskFilter.done,
                    showCheckmark: false,
                    onSelected: (_) =>
                        setState(() => _filter = _TaskFilter.done),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),

        // Task list
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'لا توجد مهام في هذه القائمة',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final task = filtered[index];
                    return Card(
                      key: ValueKey(task.id),
                      child: ListTile(
                        onTap: () => _toggleTask(task),
                        leading: Checkbox(
                          value: task.isDone,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                          onChanged: (_) => _toggleTask(task),
                        ),
                        title: Text(
                          task.title,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            decoration: task.isDone
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            color: task.isDone
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface,
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: 'حذف',
                          onPressed: () => _deleteTask(task),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.error,
                          ),
                        ),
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
// Tab 3: Bill Splitter (SAR)
// ---------------------------------------------------------------------------

class BillSplitterPage extends StatefulWidget {
  const BillSplitterPage({super.key});

  @override
  State<BillSplitterPage> createState() => _BillSplitterPageState();
}

class _BillSplitterPageState extends State<BillSplitterPage> {
  final TextEditingController _amountController = TextEditingController(
    text: '120',
  );
  int _people = 2;
  int _tipPercent = 0;

  static const List<int> _tipOptions = [0, 5, 10, 15];

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  double get _baseAmount =>
      double.tryParse(_amountController.text.replaceAll(',', '.')) ?? 0.0;

  double get _tipAmount => _baseAmount * (_tipPercent / 100.0);

  double get _grandTotal => _baseAmount + _tipAmount;

  double get _perPerson => _people > 0 ? _grandTotal / _people : 0.0;

  String _formatSar(double value) => '${value.toStringAsFixed(2)} ر.س';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Result hero card
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [
                  scheme.primary,
                  scheme.primary.withAlpha(205),
                ],
              ),
              boxShadow: [
                BoxShadow(
                  color: scheme.primary.withAlpha(70),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  'على كل شخص',
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onPrimary.withAlpha(220),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _formatSar(_perPerson),
                  key: const Key('per_person_total'),
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                    color: scheme.onPrimary,
                  ),
                ),
                const SizedBox(height: 16),
                Divider(color: scheme.onPrimary.withAlpha(60)),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MiniMetric(
                      label: 'الإجمالي مع الإضافة',
                      value: _formatSar(_grandTotal),
                      color: scheme.onPrimary,
                    ),
                    _MiniMetric(
                      label: 'مبلغ الإضافة',
                      value: _formatSar(_tipAmount),
                      color: scheme.onPrimary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Amount input card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'مبلغ الفاتورة (ر.س)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const Key('bill_amount_field'),
                    controller: _amountController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.payments_outlined),
                      suffixText: 'ر.س',
                      hintText: '0.00',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // People stepper card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'عدد الأشخاص',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'قسّم المبلغ بالتساوي',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    onPressed: _people > 1
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(() => _people -= 1);
                          }
                        : null,
                    icon: const Icon(Icons.remove_rounded),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Text(
                      '$_people',
                      key: const Key('people_count_text'),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    key: const Key('increment_people_button'),
                    onPressed: _people < 30
                        ? () {
                            HapticFeedback.selectionClick();
                            setState(() => _people += 1);
                          }
                        : null,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Tip selector card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'إضافة خدمة / إكرامية (اختياري)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _tipOptions.map((pct) {
                      final selected = _tipPercent == pct;
                      return ChoiceChip(
                        label: Text(pct == 0 ? 'بدون' : '$pct%'),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_) {
                          HapticFeedback.selectionClick();
                          setState(() => _tipPercent = pct);
                        },
                      );
                    }).toList(),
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

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: color.withAlpha(200)),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      ],
    );
  }
}
