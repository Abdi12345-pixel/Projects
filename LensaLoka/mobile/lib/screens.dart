import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:rive/rive.dart' as rive;
import 'package:table_calendar/table_calendar.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

const _categories = ['Wedding', 'Wisuda', 'Event'];
const _categoryLabels = {
  'Wedding': 'Pernikahan',
  'Wisuda': 'Wisuda',
  'Event': 'Acara',
};
const _green = Color(0xFF2D3C26);
const _gold = Color(0xFFC2A05B);
const _paper = Color(0xFFFFFCF4);
const _mutedInk = Color(0xFF776F5C);

IconData _categoryIcon(String category) => switch (category) {
  'Wedding' => Icons.favorite_border,
  'Wisuda' => Icons.school_outlined,
  'Event' => Icons.celebration_outlined,
  _ => Icons.auto_awesome_outlined,
};
final _rupiah = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

String _money(Object? value) {
  final amount = value is num ? value : num.tryParse('$value') ?? 0;
  return _rupiah.format(amount);
}

String _dateLabel(Object? value) {
  if (value == null) return '-';
  final date = DateTime.tryParse('$value');
  return date == null
      ? '$value'
      : DateFormat('dd MMMM yyyy', 'id_ID').format(date.toLocal());
}

Map<String, dynamic> _map(Object? value) =>
    value is Map<String, dynamic> ? value : <String, dynamic>{};

List<Map<String, dynamic>> _list(Object? value) {
  if (value is! List) return [];
  return value.whereType<Map<String, dynamic>>().toList();
}

void _message(BuildContext context, String text, {bool error = false}) {
  _showMessage(ScaffoldMessenger.of(context), text, error: error);
}

void _showMessage(
  ScaffoldMessengerState messenger,
  String text, {
  bool error = false,
}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error ? Colors.red.shade700 : _green,
      ),
    );
}

Future<void> _confirmSignOut(
  BuildContext context,
  Future<void> Function() onSignOut,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Keluar dari aplikasi?'),
      content: const Text('Sesi kamu akan dihapus dari perangkat ini.'),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Batal'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Keluar'),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;
  try {
    await onSignOut();
  } catch (error) {
    if (context.mounted) {
      _message(context, 'Gagal keluar: $error', error: true);
    }
  }
}

class AppShell extends StatefulWidget {
  const AppShell({
    required this.api,
    required this.user,
    required this.onUserChanged,
    required this.onSignOut,
    this.initialBookingId,
    this.startupMessage,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic>? user;
  final ValueChanged<Map<String, dynamic>> onUserChanged;
  final Future<void> Function() onSignOut;
  final int? initialBookingId;
  final String? startupMessage;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  Timer? _chatPolling;
  int _unreadChatCount = 0;

  @override
  void initState() {
    super.initState();
    _startChatPolling();
    if (widget.initialBookingId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.user == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => BookingDetailScreen(
              api: widget.api,
              bookingId: widget.initialBookingId!,
              user: widget.user,
            ),
          ),
        );
      });
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?['id'] != widget.user?['id']) {
      _unreadChatCount = 0;
      _startChatPolling();
    }
  }

  void _startChatPolling() {
    _chatPolling?.cancel();
    if (widget.user == null) return;
    _pollChat(announce: false);
    _chatPolling = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _pollChat(),
    );
  }

  Future<void> _pollChat({bool announce = true}) async {
    if (widget.user == null) return;
    try {
      final conversations = await widget.api.chatInbox();
      final unread = conversations.fold<int>(
        0,
        (total, conversation) =>
            total + ((conversation['unread_count'] as num?)?.toInt() ?? 0),
      );
      if (!mounted) return;
      if (announce && unread > _unreadChatCount) {
        _showMessage(ScaffoldMessenger.of(context), 'Ada pesan baru masuk.');
      }
      setState(() => _unreadChatCount = unread);
    } on ApiException {
      // Polling errors should not interrupt the current screen.
    } catch (_) {
      // The next polling cycle will retry automatically.
    }
  }

  @override
  void dispose() {
    _chatPolling?.cancel();
    super.dispose();
  }

  Future<bool> _requireLogin() async {
    if (widget.user != null) return true;
    return await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => AuthScreen(
              api: widget.api,
              onUserChanged: widget.onUserChanged,
            ),
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          MarketplaceScreen(
            api: widget.api,
            user: user,
            startupMessage: widget.startupMessage,
            requireLogin: _requireLogin,
            chatUnreadCount: _unreadChatCount,
          ),
          BookingsScreen(
            api: widget.api,
            user: user,
            onNavigate: (index) => setState(() => _tab = index),
          ),
          ProfileScreen(
            api: widget.api,
            user: user,
            onUserChanged: widget.onUserChanged,
            onSignOut: widget.onSignOut,
            onSignIn: _requireLogin,
            chatUnreadCount: _unreadChatCount,
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: 'Jelajahi',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: user?['role'] == 'vendor' ? 'Pesanan' : 'Riwayat',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unreadChatCount > 0,
              label: Text('$_unreadChatCount'),
              child: Icon(Icons.person_outline),
            ),
            selectedIcon: Badge(
              isLabelVisible: _unreadChatCount > 0,
              label: Text('$_unreadChatCount'),
              child: Icon(Icons.person),
            ),
            label: user?['role'] == 'vendor' ? 'Kelola' : 'Akun',
          ),
        ],
      ),
    );
  }
}

class MarketplaceScreen extends StatefulWidget {
  const MarketplaceScreen({
    required this.api,
    required this.user,
    required this.requireLogin,
    this.chatUnreadCount = 0,
    this.startupMessage,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic>? user;
  final Future<bool> Function() requireLogin;
  final int chatUnreadCount;
  final String? startupMessage;

  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen> {
  final _search = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _searchDebounce;
  List<Map<String, dynamic>> _vendors = [];
  String _category = '';
  String _sort = '';
  Set<int> _favoriteIds = {};
  bool _showFavoritesOnly = false;
  int _unreadCount = 0;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    _loadFavorites();
    _loadNotificationCount();
  }

  @override
  void didUpdateWidget(covariant MarketplaceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?['id'] != widget.user?['id']) _loadNotificationCount();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _visibleVendors => _showFavoritesOnly
      ? _vendors.where((vendor) => _favoriteIds.contains(vendor['id'])).toList()
      : _vendors;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vendors = await widget.api.vendors(
        search: _search.text,
        category: _category,
        sort: _sort,
      );
      if (mounted) setState(() => _vendors = vendors);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat terhubung ke server: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _loadFavorites() async {
    final favorites = await widget.api.favoriteVendorIds();
    if (mounted) setState(() => _favoriteIds = favorites);
  }

  Future<void> _toggleFavorite(int vendorId) async {
    final favorites = await widget.api.toggleFavoriteVendor(vendorId);
    if (mounted) setState(() => _favoriteIds = favorites);
  }

  Future<void> _loadNotificationCount() async {
    if (widget.user == null) {
      if (mounted) setState(() => _unreadCount = 0);
      return;
    }
    try {
      final inbox = await widget.api.notificationInbox();
      if (mounted) {
        setState(() => _unreadCount = inbox['unread_count'] as int? ?? 0);
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Notifikasi tidak dapat dimuat: $error', error: true);
      }
    }
  }

  Future<void> _openNotifications() async {
    if (widget.user == null && !await widget.requireLogin()) return;
    if (!mounted || widget.user == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            NotificationsScreen(api: widget.api, user: widget.user!),
      ),
    );
    await _loadNotificationCount();
  }

  Future<void> _openChatInbox() async {
    if (widget.user == null && !await widget.requireLogin()) return;
    if (!mounted || widget.user == null) return;
    final currentUser = await widget.api.me();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatInboxScreen(api: widget.api, user: currentUser),
      ),
    );
  }

  Future<void> _openVendor(Map<String, dynamic> vendor) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VendorDetailScreen(
          api: widget.api,
          vendorId: vendor['id'] as int,
          user: widget.user,
          requireLogin: widget.requireLogin,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Image.asset(
          'assets/brand/lensaloka_logo.png',
          key: const ValueKey('lensaloka-logo'),
          height: 64,
          fit: BoxFit.contain,
          semanticLabel: 'LensaLoka',
        ),
        actions: [
          IconButton(
            tooltip: 'Buka percakapan',
            onPressed: _openChatInbox,
            icon: Badge(
              isLabelVisible: widget.chatUnreadCount > 0,
              smallSize: 9,
              largeSize: 9,
              backgroundColor: Colors.red,
              child: const Icon(Icons.chat_bubble_outline, color: _gold),
            ),
          ),
          IconButton(
            tooltip: 'Lihat pembaruan pesanan',
            onPressed: _openNotifications,
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text('$_unreadCount'),
              child: const Icon(Icons.notifications_outlined, color: _gold),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          controller: _scrollController,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            if (widget.startupMessage != null)
              _Notice(
                message:
                    'Sesi tersimpan belum dapat diperiksa. ${widget.startupMessage}',
                error: true,
              ),
            Container(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF1F3028), Color(0xFF405540)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x331F3028),
                    blurRadius: 18,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ScrollWordReveal(
                    controller: _scrollController,
                    text: widget.user == null
                        ? 'Temukan tim dokumentasi untuk hari pentingmu.'
                        : 'Siap merencanakan dokumentasi, ${widget.user!['name']}?',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: const Color(0xFFF2D58A),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Bandingkan portofolio, paket, dan jadwal fotografer atau videografer di kotamu.',
                    style: TextStyle(color: Color(0xFFF5EFDF), height: 1.45),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _search,
                    textInputAction: TextInputAction.search,
                    onChanged: _onSearchChanged,
                    onSubmitted: (_) => _load(),
                    decoration: InputDecoration(
                      hintText:
                          'Cari fotografer, videografer, brand, atau kota',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        onPressed: _load,
                        icon: const Icon(Icons.arrow_forward),
                      ),
                      filled: true,
                      fillColor: _paper,
                    ),
                  ),
                  if (widget.user == null) ...[
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      onPressed: () => widget.requireLogin(),
                      icon: const Icon(Icons.login),
                      label: const Text('Masuk untuk mulai memesan'),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE9E2D2),
                        foregroundColor: _green,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Pilih kebutuhan dokumentasimu',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                primary: false,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(right: 4),
                children: [
                  _CategoryChip(
                    label: 'Semua',
                    icon: Icons.grid_view_outlined,
                    selected: _category.isEmpty,
                    onTap: () {
                      setState(() => _category = '');
                      _load();
                    },
                  ),
                  ..._categories.map(
                    (category) => _CategoryChip(
                      label: _categoryLabels[category] ?? category,
                      icon: _categoryIcon(category),
                      selected: _category == category,
                      onTap: () {
                        setState(() => _category = category);
                        _load();
                      },
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FilterChip(
                  label: const Text('Tersimpan'),
                  selected: _showFavoritesOnly,
                  onSelected: (selected) =>
                      setState(() => _showFavoritesOnly = selected),
                ),
                const Spacer(),
                PopupMenuButton<String>(
                  tooltip: 'Urutkan vendor',
                  initialValue: _sort,
                  onSelected: (sort) {
                    setState(() => _sort = sort);
                    _load();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: '', child: Text('Rekomendasi')),
                    PopupMenuItem(
                      value: 'price_asc',
                      child: Text('Harga terendah'),
                    ),
                    PopupMenuItem(
                      value: 'rating_desc',
                      child: Text('Rating tertinggi'),
                    ),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        const Icon(Icons.sort, size: 18, color: _green),
                        const SizedBox(width: 4),
                        Text(
                          _sort == 'price_asc'
                              ? 'Harga'
                              : _sort == 'rating_desc'
                              ? 'Rating'
                              : 'Urutkan',
                          style: const TextStyle(color: _green, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _category.isEmpty
                        ? _showFavoritesOnly
                              ? 'Vendor favorit'
                              : 'Rekomendasi vendor'
                        : 'Vendor ${_categoryLabels[_category] ?? _category}',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '${_visibleVendors.length} vendor tersedia',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading && _vendors.isEmpty)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 4,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 1000
                      ? 4
                      : MediaQuery.sizeOf(context).width >= 700
                      ? 3
                      : 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                  childAspectRatio: 0.56,
                ),
                itemBuilder: (_, _) => const _VendorSkeletonCard(),
              )
            else if (_error != null)
              _ErrorPanel(message: _error!, onRetry: _load)
            else if (_visibleVendors.isEmpty)
              const _EmptyPanel(
                icon: Icons.favorite_border,
                title: 'Belum menemukan vendor yang cocok',
                subtitle:
                    'Coba cari nama brand, kota, atau kategori dokumentasi lain.',
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _visibleVendors.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: MediaQuery.sizeOf(context).width >= 1000
                      ? 4
                      : MediaQuery.sizeOf(context).width >= 700
                      ? 3
                      : 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 14,
                  // The card contains a relatively tall portfolio image plus
                  // vendor details. Keep extra vertical room on narrow phones
                  // so Flutter does not render a yellow/black overflow stripe.
                  childAspectRatio: 0.56,
                ),
                itemBuilder: (context, index) {
                  final vendor = _visibleVendors[index];
                  return _VendorCard(
                    api: widget.api,
                    vendor: vendor,
                    index: index,
                    onTap: () => _openVendor(vendor),
                    isFavorite: _favoriteIds.contains(vendor['id']),
                    onFavoriteTap: () => _toggleFavorite(vendor['id'] as int),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ScrollWordReveal extends StatelessWidget {
  const _ScrollWordReveal({
    required this.controller,
    required this.text,
    required this.style,
  });

  final ScrollController controller;
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: style);
  }
}

class _VendorSkeletonCard extends StatelessWidget {
  const _VendorSkeletonCard();

  @override
  Widget build(BuildContext context) {
    final fill = Colors.black.withValues(alpha: 0.07);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ColoredBox(color: fill)),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 16, width: 130, color: fill),
                const SizedBox(height: 10),
                Container(height: 12, width: 90, color: fill),
                const SizedBox(height: 10),
                Container(height: 12, width: 110, color: fill),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VendorCard extends StatefulWidget {
  const _VendorCard({
    required this.api,
    required this.vendor,
    required this.index,
    required this.onTap,
    required this.isFavorite,
    required this.onFavoriteTap,
  });

  final ApiClient api;
  final Map<String, dynamic> vendor;
  final int index;
  final VoidCallback onTap;
  final bool isFavorite;
  final VoidCallback onFavoriteTap;

  @override
  State<_VendorCard> createState() => _VendorCardState();
}

class _VendorCardState extends State<_VendorCard>
    with TickerProviderStateMixin {
  late final AnimationController _entryController;
  late final AnimationController _hoverController;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
    _hoverController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    Future<void>.delayed(Duration(milliseconds: widget.index * 70), () {
      if (mounted) _entryController.forward();
    });
  }

  @override
  void dispose() {
    _entryController.dispose();
    _hoverController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final packages = _list(widget.vendor['packages']);
    final price = packages.isEmpty ? null : packages.first['price'];
    return MouseRegion(
      onEnter: (_) => _hoverController.forward(),
      onExit: (_) => _hoverController.reverse(),
      cursor: SystemMouseCursors.click,
      child: AnimatedBuilder(
        animation: Listenable.merge([_entryController, _hoverController]),
        builder: (context, child) {
          final entry = Curves.easeOutCubic.transform(_entryController.value);
          final hover = Curves.easeOut.transform(_hoverController.value);
          return Opacity(
            opacity: entry,
            child: Transform.translate(
              offset: Offset(0, 24 * (1 - entry)),
              child: Transform.scale(
                scale: 1 + (hover * 0.025),
                child: Card(
                  elevation: 1 + (hover * 5),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: widget.onTap,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Stack(
                          children: [
                            _PortfolioImage(
                              api: widget.api,
                              vendor: widget.vendor,
                              height: 148,
                            ),
                            Positioned(
                              left: 9,
                              top: 9,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: _paper.withValues(alpha: 0.94),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  _categoryLabels['${widget.vendor['specialization']}'] ??
                                      '${widget.vendor['specialization'] ?? 'Vendor'}',
                                  style: const TextStyle(
                                    color: _green,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 6,
                              top: 5,
                              child: IconButton.filledTonal(
                                tooltip: widget.isFavorite
                                    ? 'Hapus dari favorit'
                                    : 'Simpan ke favorit',
                                onPressed: widget.onFavoriteTap,
                                style: IconButton.styleFrom(
                                  backgroundColor: _paper.withValues(
                                    alpha: 0.94,
                                  ),
                                  foregroundColor: widget.isFavorite
                                      ? Colors.red.shade700
                                      : _green,
                                  padding: const EdgeInsets.all(8),
                                  minimumSize: const Size(36, 36),
                                ),
                                icon: Icon(
                                  widget.isFavorite
                                      ? Icons.favorite
                                      : Icons.favorite_border,
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(11, 10, 11, 11),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${widget.vendor['brand_name'] ?? 'Vendor'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                              if (widget.vendor['premium_active'] == true)
                                const Padding(
                                  padding: EdgeInsets.only(top: 5),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.workspace_premium,
                                        size: 15,
                                        color: _gold,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Premium Vendor',
                                        style: TextStyle(
                                          color: _gold,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 4),
                              Text(
                                '${widget.vendor['city'] ?? '-'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _mutedInk,
                                  fontSize: 12,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.collections_outlined,
                                    size: 15,
                                    color: _gold,
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      '${widget.vendor['portfolio_count'] ?? 0} karya',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                                  const Icon(
                                    Icons.arrow_forward_ios,
                                    size: 12,
                                    color: _green,
                                  ),
                                ],
                              ),
                              if (price != null) ...[
                                const SizedBox(height: 7),
                                Text(
                                  'Mulai ${_money(price)}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: _green,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PortfolioImage extends StatelessWidget {
  const _PortfolioImage({
    required this.api,
    required this.vendor,
    this.height = 200,
  });

  final ApiClient api;
  final Map<String, dynamic> vendor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final portfolio = _list(vendor['portfolio']);
    final imageUrl = portfolio.isEmpty
        ? null
        : api.resolveMediaUrl(portfolio.first['image_url'])?.toString();
    final imageCacheWidth =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round();
    return SizedBox(
      height: height,
      width: double.infinity,
      child: imageUrl == null
          ? _imagePlaceholder()
          : Image.network(
              imageUrl,
              fit: BoxFit.cover,
              cacheWidth: imageCacheWidth,
              errorBuilder: (_, _, _) => _imagePlaceholder(),
            ),
    );
  }

  Widget _imagePlaceholder() => Container(
    color: const Color(0xFFE9E2D2),
    child: const Center(
      child: Icon(Icons.photo_camera_outlined, size: 42, color: _green),
    ),
  );
}

class VendorDetailScreen extends StatefulWidget {
  const VendorDetailScreen({
    required this.api,
    required this.vendorId,
    required this.user,
    required this.requireLogin,
    super.key,
  });

  final ApiClient api;
  final int vendorId;
  final Map<String, dynamic>? user;
  final Future<bool> Function() requireLogin;

  @override
  State<VendorDetailScreen> createState() => _VendorDetailScreenState();
}

class _VendorDetailScreenState extends State<VendorDetailScreen> {
  Map<String, dynamic>? _vendor;
  List<Map<String, dynamic>> _reviews = [];
  List<Map<String, dynamic>> _slots = [];
  DateTime _focusedDay = DateTime.now();
  DateTime? _selectedDay;
  TimeOfDay? _selectedTime;
  int? _selectedPackage;
  final _locationController = TextEditingController();
  int _section = 0;
  String? _error;
  bool _loading = true;
  bool _saving = false;

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vendor = await widget.api.vendor(widget.vendorId);
      final slots = await widget.api.calendar(widget.vendorId, _focusedDay);
      final reviews = await widget.api.vendorReviews(widget.vendorId);
      if (mounted) {
        setState(() {
          _vendor = vendor;
          _slots = slots;
          _reviews = _list(reviews['data']);
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Tidak dapat memuat profil: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _unavailable(DateTime day) => _slots.any((slot) {
    final date = DateTime.parse('${slot['date']}');
    return isSameDay(date, day);
  });

  Future<void> _book() async {
    final location = _locationController.text.trim();
    if (_selectedPackage == null || _selectedDay == null) {
      _message(context, 'Pilih paket dan tanggal yang tersedia.', error: true);
      return;
    }
    if (location.length < 5) {
      _message(
        context,
        'Masukkan alamat atau lokasi acara yang lengkap.',
        error: true,
      );
      return;
    }
    if (_selectedTime == null) {
      _message(context, 'Pilih jam mulai acara.', error: true);
      return;
    }
    final eventAt = DateTime(
      _selectedDay!.year,
      _selectedDay!.month,
      _selectedDay!.day,
      _selectedTime!.hour,
      _selectedTime!.minute,
    );
    if (eventAt.isBefore(DateTime.now())) {
      _message(
        context,
        'Tanggal dan jam acara harus berada di masa depan.',
        error: true,
      );
      return;
    }
    if (!await widget.requireLogin()) return;
    setState(() => _saving = true);
    try {
      final booking = await widget.api.createBooking(
        vendorId: widget.vendorId,
        packageId: _selectedPackage!,
        date: _selectedDay!,
        eventLocation: location,
        eventTime:
            '${_selectedTime!.hour.toString().padLeft(2, '0')}:${_selectedTime!.minute.toString().padLeft(2, '0')}',
      );
      if (!mounted) return;
      final currentUser = await widget.api.me();
      if (!mounted) return;
      _message(
        context,
        'Tanggal berhasil dikunci. Silakan lanjutkan pembayaran DP.',
      );
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BookingDetailScreen(
            api: widget.api,
            bookingId: booking['id'] as int,
            user: currentUser,
          ),
        ),
      );
      await _load();
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) _message(context, 'Pemesanan gagal: $error', error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _contactVendor() async {
    if (!await widget.requireLogin() || !mounted) return;
    final currentUser = await widget.api.me();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          api: widget.api,
          vendorId: widget.vendorId,
          vendorName: '${_vendor?['brand_name'] ?? 'Vendor'}',
          user: currentUser,
        ),
      ),
    );
  }

  Future<void> _reportVendor() async {
    if (!await widget.requireLogin() || !mounted) return;
    final description = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var category = 'inappropriate_content';
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Laporkan profil vendor'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  items: const [
                    DropdownMenuItem(
                      value: 'inappropriate_content',
                      child: Text('Konten tidak sesuai'),
                    ),
                    DropdownMenuItem(
                      value: 'false_information',
                      child: Text('Informasi tidak akurat'),
                    ),
                    DropdownMenuItem(value: 'other', child: Text('Lainnya')),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => category = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: description,
                  minLines: 3,
                  maxLines: 5,
                  maxLength: 2000,
                  decoration: const InputDecoration(
                    labelText: 'Ceritakan masalahnya',
                    alignLabelWithHint: true,
                  ),
                  validator: (value) => (value?.trim().length ?? 0) < 10
                      ? 'Tulis sedikitnya 10 karakter.'
                      : null,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(context, true);
                }
              },
              child: const Text('Kirim laporan'),
            ),
          ],
        ),
      ),
    );
    if (submitted != true || !mounted) {
      description.dispose();
      return;
    }

    try {
      await widget.api.reportVendor(
        vendorId: widget.vendorId,
        category: category,
        description: description.text.trim(),
      );
      if (mounted) _message(context, 'Laporan dikirim untuk ditinjau admin.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Gagal mengirim laporan: $error', error: true);
      }
    } finally {
      description.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final vendor = _vendor;
    return Scaffold(
      appBar: AppBar(
        title: Text(vendor?['brand_name'] as String? ?? 'Profil vendor'),
        actions: [
          if (widget.user?['id'] != widget.vendorId)
            IconButton(
              tooltip: 'Laporkan vendor',
              onPressed: _reportVendor,
              icon: const Icon(Icons.flag_outlined),
            ),
        ],
      ),
      body: _loading && vendor == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && vendor == null
          ? _ErrorPanel(message: _error!, onRetry: _load)
          : vendor == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              children: [
                _PortfolioImage(api: widget.api, vendor: vendor, height: 220),
                const SizedBox(height: 18),
                Text(
                  '${vendor['brand_name']}',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.star, color: _gold, size: 18),
                    const SizedBox(width: 4),
                    Text(
                      '${vendor['average_rating'] ?? 0} (${vendor['reviews_count'] ?? 0})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${vendor['specialization']} · ${vendor['city']}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _mutedInk),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _contactVendor,
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('Tanya vendor tentang paket'),
                ),
                const SizedBox(height: 20),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      label: Text('Karya pilihan'),
                      icon: Icon(Icons.photo_library_outlined),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('Paket dan jadwal tersedia'),
                      icon: Icon(Icons.sell_outlined),
                    ),
                  ],
                  selected: {_section},
                  onSelectionChanged: (value) =>
                      setState(() => _section = value.first),
                ),
                const SizedBox(height: 18),
                if (_section == 0) ...[
                  _PortfolioGrid(
                    api: widget.api,
                    items: _list(vendor['portfolio']),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Cerita dari klien',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (_reviews.isEmpty)
                    const _EmptyPanel(
                      icon: Icons.star_outline,
                      title: 'Belum ada ulasan dari klien',
                      subtitle:
                          'Ulasan akan muncul setelah proyek dokumentasi selesai.',
                    )
                  else
                    ..._reviews.map((review) => _ReviewCard(review: review)),
                ] else ...[
                  ..._list(vendor['packages']).map(
                    (package) => _PackageTile(
                      package: package,
                      selected: _selectedPackage == package['id'],
                      onSelect: () => setState(
                        () => _selectedPackage = package['id'] as int,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Pilih tanggal',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pilih tanggal yang masih tersedia untuk mengunci jadwal.',
                  ),
                  const SizedBox(height: 12),
                  _AvailabilityCalendar(
                    focusedDay: _focusedDay,
                    selectedDay: _selectedDay,
                    unavailable: _unavailable,
                    onPageChanged: (day) async {
                      final messenger = ScaffoldMessenger.of(context);
                      setState(() => _focusedDay = day);
                      try {
                        final slots = await widget.api.calendar(
                          widget.vendorId,
                          day,
                        );
                        if (mounted) setState(() => _slots = slots);
                      } on ApiException catch (error) {
                        if (!mounted) return;
                        _showMessage(messenger, error.message, error: true);
                      }
                    },
                    onDaySelected: (selected, focused) => setState(() {
                      _selectedDay = selected;
                      _focusedDay = focused;
                    }),
                  ),
                  const SizedBox(height: 4),
                  const _CalendarLegend(),
                  const SizedBox(height: 12),
                  if (_selectedDay != null)
                    Text(
                      'Tanggal dipilih: ${_dateLabel(_selectedDay!.toIso8601String())}',
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _locationController,
                    maxLength: 500,
                    decoration: InputDecoration(
                      labelText: 'Lokasi acara',
                      hintText:
                          'Contoh: Gedung Graha Citra, Jl. Sudirman No. 10',
                      prefixIcon: const Icon(Icons.location_on_outlined),
                    ),
                  ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    onPressed: _saving
                        ? null
                        : () async {
                            final time = await showTimePicker(
                              context: context,
                              initialTime:
                                  _selectedTime ??
                                  const TimeOfDay(hour: 10, minute: 0),
                            );
                            if (time != null && mounted) {
                              setState(() => _selectedTime = time);
                            }
                          },
                    icon: const Icon(Icons.schedule_outlined),
                    label: Text(
                      _selectedTime == null
                          ? 'Pilih jam mulai acara'
                          : 'Jam acara: ${_selectedTime!.format(context)}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Lokasi, tanggal, dan jam akan dikirim ke vendor untuk konfirmasi booking.',
                    style: TextStyle(color: _mutedInk, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _saving ? null : _book,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.event_available_outlined),
                    label: Text(
                      _saving
                          ? 'Menyimpan permintaan...'
                          : 'Ajukan tanggal ini',
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _PortfolioGrid extends StatelessWidget {
  const _PortfolioGrid({required this.api, required this.items});

  final ApiClient api;
  final List<Map<String, dynamic>> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const _EmptyPanel(
        icon: Icons.photo_library_outlined,
        title: 'Belum ada karya yang ditampilkan',
        subtitle: 'Vendor belum mengunggah contoh dokumentasi ke profil ini.',
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 0.88,
      ),
      itemBuilder: (context, index) {
        final item = items[index];
        final imageUrl = api.resolveMediaUrl(item['image_url'])?.toString();
        final imageCacheWidth =
            (MediaQuery.sizeOf(context).width /
                    2 *
                    MediaQuery.devicePixelRatioOf(context))
                .round();
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.network(
                imageUrl ?? '',
                fit: BoxFit.cover,
                cacheWidth: imageCacheWidth,
                errorBuilder: (_, _, _) => Container(
                  color: const Color(0xFFE9E2D2),
                  child: const Icon(
                    Icons.photo_outlined,
                    size: 40,
                    color: _green,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomLeft,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  color: Colors.black54,
                  child: Text(
                    '${item['caption'] ?? item['category']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});

  final Map<String, dynamic> review;

  @override
  Widget build(BuildContext context) {
    final rating = (review['rating'] as num?)?.toInt() ?? 0;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${review['client_name'] ?? 'Klien'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                ...List.generate(
                  5,
                  (index) => Icon(
                    index < rating ? Icons.star : Icons.star_border,
                    color: _gold,
                    size: 16,
                  ),
                ),
              ],
            ),
            if ((review['comment'] as String?)?.isNotEmpty ?? false) ...[
              const SizedBox(height: 7),
              Text('${review['comment']}'),
            ],
          ],
        ),
      ),
    );
  }
}

class _PackageTile extends StatelessWidget {
  const _PackageTile({
    required this.package,
    required this.selected,
    required this.onSelect,
  });

  final Map<String, dynamic> package;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: selected ? _gold : const Color(0xFFE2D4B5),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.photo_camera_outlined, color: _gold),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${package['name']}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${package['duration_hours']} jam · ${package['photo_count']} foto · ${package['video_count']} video',
                        ),
                        if ((package['description'] as String?)?.isNotEmpty ??
                            false) ...[
                          const SizedBox(height: 4),
                          Text(
                            '${package['description']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _money(package['price']),
                      style: const TextStyle(
                        color: _green,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onSelect,
                    icon: Icon(
                      selected ? Icons.check_circle : Icons.add_circle_outline,
                      size: 18,
                    ),
                    label: Text(selected ? 'Dipilih' : 'Pilih paket'),
                    style: TextButton.styleFrom(
                      foregroundColor: selected ? _green : _mutedInk,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvailabilityCalendar extends StatelessWidget {
  const _AvailabilityCalendar({
    required this.focusedDay,
    required this.selectedDay,
    required this.unavailable,
    required this.onPageChanged,
    required this.onDaySelected,
    this.allowUnavailableSelection = false,
  });

  final DateTime focusedDay;
  final DateTime? selectedDay;
  final bool Function(DateTime day) unavailable;
  final ValueChanged<DateTime> onPageChanged;
  final void Function(DateTime selected, DateTime focused) onDaySelected;
  final bool allowUnavailableSelection;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: TableCalendar(
          locale: 'id_ID',
          firstDay: DateTime.now(),
          lastDay: DateTime.now().add(const Duration(days: 730)),
          focusedDay: focusedDay,
          selectedDayPredicate: (day) => isSameDay(selectedDay, day),
          enabledDayPredicate: (day) {
            final isPast = DateTime(
              day.year,
              day.month,
              day.day,
            ).isBefore(DateTime.now().subtract(const Duration(days: 1)));
            return !isPast && (allowUnavailableSelection || !unavailable(day));
          },
          onDaySelected: onDaySelected,
          onPageChanged: onPageChanged,
          headerStyle: const HeaderStyle(
            formatButtonVisible: false,
            titleCentered: true,
            leftChevronIcon: Icon(Icons.chevron_left, color: _green),
            rightChevronIcon: Icon(Icons.chevron_right, color: _green),
          ),
          calendarStyle: const CalendarStyle(
            outsideDaysVisible: false,
            selectedDecoration: BoxDecoration(
              color: _gold,
              shape: BoxShape.circle,
            ),
            todayDecoration: BoxDecoration(
              color: Color(0xFFE6E9D9),
              shape: BoxShape.circle,
            ),
            selectedTextStyle: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          calendarBuilders: CalendarBuilders(
            defaultBuilder: (context, day, focusedDay) {
              if (!unavailable(day)) return null;
              return Center(
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE9E2D2),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${day.day}',
                    style: const TextStyle(
                      color: _mutedInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
            disabledBuilder: (context, day, focusedDay) {
              if (!unavailable(day)) return null;
              return Center(
                child: Container(
                  width: 36,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: Color(0xFFE9E2D2),
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '${day.day}',
                    style: const TextStyle(
                      color: _mutedInk,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _CalendarLegend extends StatelessWidget {
  const _CalendarLegend();

  @override
  Widget build(BuildContext context) {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _LegendItem(color: Color(0xFFE6E9D9), label: 'Hari ini'),
        SizedBox(width: 18),
        _LegendItem(color: _gold, label: 'Dipilih'),
        SizedBox(width: 18),
        _LegendItem(color: Color(0xFFE9E2D2), label: 'Penuh'),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 11, color: _mutedInk)),
      ],
    );
  }
}

class BookingsScreen extends StatefulWidget {
  const BookingsScreen({
    required this.api,
    required this.user,
    required this.onNavigate,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic>? user;
  final ValueChanged<int> onNavigate;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  List<Map<String, dynamic>> _bookings = [];
  String _filter = 'all';
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BookingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user?['id'] != widget.user?['id']) _load();
  }

  Future<void> _load() async {
    if (widget.user == null) {
      setState(() {
        _bookings = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final bookings = await widget.api.bookings();
      if (mounted) setState(() => _bookings = bookings);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat memuat pesanan: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BookingDetailScreen(
          api: widget.api,
          bookingId: booking['id'] as int,
          user: widget.user,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final visibleBookings = _bookings.where((booking) {
      if (_filter == 'active') {
        return ![
          'completed',
          'rejected',
          'cancelled',
          'expired',
        ].contains(booking['status']);
      }
      if (_filter == 'completed') return booking['status'] == 'completed';
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.user?['role'] == 'vendor'
              ? 'Pesanan masuk'
              : 'Riwayat pesanan',
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
            ? _ErrorPanel(message: _error!, onRetry: _load)
            : widget.user == null
            ? _BookingEmptyState(
                icon: Icons.lock_outline,
                title: 'Masuk untuk melihat proyekmu',
                subtitle:
                    'Pilih vendor dokumentasi, ajukan tanggal, lalu pantau prosesnya di sini.',
                actionLabel: 'Cari vendor dokumentasi',
                onAction: () => widget.onNavigate(0),
              )
            : _bookings.isEmpty
            ? _BookingEmptyState(
                icon: widget.user?['role'] == 'vendor'
                    ? Icons.event_available_outlined
                    : Icons.photo_camera_back_outlined,
                title: widget.user?['role'] == 'vendor'
                    ? 'Belum ada permintaan proyek'
                    : 'Belum ada proyek dokumentasi',
                subtitle: widget.user?['role'] == 'vendor'
                    ? 'Permintaan proyek dari klien akan muncul di sini. Pastikan portofolio, paket, dan jadwalmu siap.'
                    : 'Pilih vendor dan tanggal acara yang sesuai. Semua tahapan proyek akan tercatat di sini.',
                actionLabel: widget.user?['role'] == 'vendor'
                    ? 'Lengkapi profil dan paket'
                    : 'Cari vendor dokumentasi',
                onAction: () =>
                    widget.onNavigate(widget.user?['role'] == 'vendor' ? 2 : 0),
              )
            : ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Semua'),
                        selected: _filter == 'all',
                        onSelected: (_) => setState(() => _filter = 'all'),
                      ),
                      ChoiceChip(
                        label: const Text('Berjalan'),
                        selected: _filter == 'active',
                        onSelected: (_) => setState(() => _filter = 'active'),
                      ),
                      ChoiceChip(
                        label: const Text('Selesai'),
                        selected: _filter == 'completed',
                        onSelected: (_) =>
                            setState(() => _filter = 'completed'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (visibleBookings.isEmpty)
                    _EmptyPanel(
                      icon: Icons.event_available_outlined,
                      title: _filter == 'completed'
                          ? 'Belum ada proyek yang selesai'
                          : 'Belum ada proyek di tahap ini',
                      subtitle: widget.user?['role'] == 'vendor'
                          ? 'Permintaan proyek dari klien akan muncul di sini.'
                          : 'Cari vendor, pilih paket, dan ajukan tanggal acara.',
                    )
                  else
                    ...visibleBookings.map((booking) {
                      final vendor = _map(booking['vendor']);
                      final package = _map(booking['package']);
                      final client = _map(booking['client']);
                      final isVendor = widget.user?['role'] == 'vendor';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFE9E2D2),
                              child: Icon(
                                Icons.camera_alt_outlined,
                                color: _green,
                              ),
                            ),
                            title: Text(
                              isVendor
                                  ? '${client['name'] ?? 'Klien'}'
                                  : '${vendor['brand_name'] ?? 'Vendor'}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                '${package['name'] ?? 'Paket'} · ${_dateLabel(booking['date'])}\n${_statusLabel('${booking['status']}')}',
                              ),
                            ),
                            isThreeLine: true,
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => _open(booking),
                          ),
                        ),
                      );
                    }),
                ],
              ),
      ),
    );
  }
}

class _BookingEmptyState extends StatelessWidget {
  const _BookingEmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Card(
                  color: _paper,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: const BorderSide(color: Color(0xFFE9E2D2)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 34,
                          backgroundColor: const Color(0xFFE9E2D2),
                          child: Icon(icon, size: 34, color: _green),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          title,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: _mutedInk,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: onAction,
                            icon: const Icon(Icons.arrow_forward),
                            label: Text(actionLabel),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class BookingDetailScreen extends StatefulWidget {
  const BookingDetailScreen({
    required this.api,
    required this.bookingId,
    required this.user,
    super.key,
  });

  final ApiClient api;
  final int bookingId;
  final Map<String, dynamic>? user;

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  Map<String, dynamic>? _booking;
  bool _loading = true;
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (widget.user?['role'] == 'client') {
        try {
          await widget.api.syncMidtransPayment(widget.bookingId);
        } on ApiException catch (error) {
          if (error.statusCode != 404 && error.statusCode != 409) rethrow;
        }
      }
      final booking = await widget.api.booking(widget.bookingId);
      if (mounted) setState(() => _booking = booking);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat memuat detail pesanan: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submitPayment(String stage) async {
    final method = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _PaymentMethodSheet(
        stage: stage,
        amount: _booking == null
            ? null
            : _booking![stage == 'deposit'
                  ? 'deposit_amount'
                  : 'balance_amount'],
      ),
    );
    if (method == null || !mounted) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih bukti dari galeri'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Foto bukti sekarang'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    final proof = await ImagePicker().pickImage(
      source: source,
      imageQuality: 85,
    );
    if (proof == null) return;
    setState(() => _working = true);
    try {
      await widget.api.submitPayment(
        bookingId: widget.bookingId,
        stage: stage,
        method: method,
        proof: proof,
      );
      await _load();
      if (mounted) {
        _message(
          context,
          'Bukti legacy tersimpan. Gunakan pembayaran Midtrans untuk konfirmasi otomatis.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) _message(context, 'Unggah bukti gagal: $error', error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _payWithMidtrans(String stage) async {
    setState(() => _working = true);
    try {
      final payment = await widget.api.createMidtransPayment(
        bookingId: widget.bookingId,
        stage: stage,
      );
      final token = payment['token'] as String?;
      final redirectUrl = token == null || token.isEmpty
          ? payment['redirect_url'] as String?
          : 'https://app.sandbox.midtrans.com/snap/v2/vtweb/$token';
      if (!await _openUrl(redirectUrl)) {
        throw const ApiException(
          'Tautan Midtrans Sandbox tidak tersedia. Periksa konfigurasi Midtrans di server.',
          502,
        );
      }
      if (mounted) {
        _message(
          context,
          'Selesaikan pembayaran di halaman Midtrans, lalu muat ulang pesanan.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Pembayaran gagal dibuka: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _confirmEvent() async {
    setState(() => _working = true);
    try {
      await widget.api.confirmEvent(widget.bookingId);
      await _load();
      if (mounted) _message(context, 'Hari H berhasil dikonfirmasi.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) _message(context, 'Konfirmasi gagal: $error', error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _acceptBooking() async {
    setState(() => _working = true);
    try {
      await widget.api.acceptBooking(widget.bookingId);
      await _load();
      if (mounted) {
        _message(context, 'Booking diterima. Klien memiliki 24 jam untuk DP.');
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Booking gagal diterima: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _rejectBooking() async {
    final reason = TextEditingController();
    final submittedReason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tolak permintaan?'),
        content: TextField(
          controller: reason,
          maxLength: 500,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Alasan (opsional)',
            hintText: 'Beri tahu klien dengan ramah',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Kembali'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, reason.text.trim()),
            child: const Text('Tolak booking'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (submittedReason == null || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.rejectBooking(
        widget.bookingId,
        reason: submittedReason.isEmpty ? null : submittedReason,
      );
      await _load();
      if (mounted) _message(context, 'Permintaan ditolak dan tanggal dilepas.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Booking gagal ditolak: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _cancelBooking() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Batalkan booking?'),
        content: const Text(
          'Jadwal akan dilepas dan vendor akan menerima notifikasi pembatalan.',
        ),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Kembali'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Batalkan'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.cancelBooking(widget.bookingId);
      await _load();
      if (mounted) _message(context, 'Booking dibatalkan dan jadwal dilepas.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) _message(context, 'Pembatalan gagal: $error', error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _editEventDetails(Map<String, dynamic> booking) async {
    final location = TextEditingController(
      text: '${booking['event_location'] ?? ''}',
    );
    final time = TextEditingController(text: '${booking['event_time'] ?? ''}');
    final values = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lengkapi detail acara'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: location,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Alamat atau lokasi acara',
                prefixIcon: Icon(Icons.location_on_outlined),
              ),
            ),
            TextField(
              controller: time,
              keyboardType: TextInputType.datetime,
              decoration: const InputDecoration(
                labelText: 'Jam acara',
                hintText: 'HH:mm, contoh 10:00',
                prefixIcon: Icon(Icons.schedule_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () {
              final validTime = RegExp(
                r'^([01]\d|2[0-3]):[0-5]\d$',
              ).hasMatch(time.text.trim());
              if (location.text.trim().length < 5 || !validTime) return;
              Navigator.pop(context, [location.text.trim(), time.text.trim()]);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    location.dispose();
    time.dispose();
    if (values == null || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.updateEventDetails(
        bookingId: widget.bookingId,
        eventLocation: values[0],
        eventTime: values[1],
      );
      await _load();
      if (mounted) _message(context, 'Lokasi dan jam acara berhasil disimpan.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _sendPreview() async {
    final preview = TextEditingController();
    final originals = TextEditingController();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kirim tautan hasil'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: preview,
              decoration: const InputDecoration(
                labelText: 'Tautan preview ber-watermark',
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: originals,
              decoration: const InputDecoration(labelText: 'Tautan file asli'),
              keyboardType: TextInputType.url,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [
              preview.text.trim(),
              originals.text.trim(),
            ]),
            child: const Text('Kirim'),
          ),
        ],
      ),
    );
    if (values == null || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.submitPreview(
        widget.bookingId,
        previewUrl: values[0],
        originalFilesUrl: values[1],
      );
      await _load();
      if (mounted) _message(context, 'Preview berhasil dikirim ke klien.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Gagal mengirim preview: $error', error: true);
      }
    } finally {
      preview.dispose();
      originals.dispose();
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _approvePreview() async {
    setState(() => _working = true);
    try {
      await widget.api.approvePreview(widget.bookingId);
      await _load();
      if (mounted) {
        _message(context, 'Hasil disetujui. Silakan lunasi pesanan.');
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) _message(context, 'Persetujuan gagal: $error', error: true);
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _requestRevision() async {
    final reason = TextEditingController();
    final submittedReason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Minta revisi'),
        content: TextField(
          controller: reason,
          maxLength: 1000,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Catatan untuk vendor',
            hintText: 'Jelaskan bagian yang perlu disesuaikan',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, reason.text.trim()),
            child: const Text('Kirim revisi'),
          ),
        ],
      ),
    );
    reason.dispose();
    if (submittedReason == null || !mounted) return;
    if (submittedReason.isEmpty) {
      _message(
        context,
        'Tambahkan catatan revisi terlebih dahulu.',
        error: true,
      );
      return;
    }
    setState(() => _working = true);
    try {
      await widget.api.requestRevision(widget.bookingId, submittedReason);
      await _load();
      if (mounted) _message(context, 'Catatan revisi dikirim ke vendor.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Permintaan revisi gagal: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _review() async {
    var rating = 5;
    final comment = TextEditingController();
    final result = await showDialog<(int, String)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Bagaimana pengalamanmu?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (index) => IconButton(
                    tooltip: '${index + 1} bintang',
                    onPressed: () => setDialogState(() => rating = index + 1),
                    icon: Icon(
                      index < rating ? Icons.star : Icons.star_border,
                      color: _gold,
                    ),
                  ),
                ),
              ),
              TextField(
                controller: comment,
                maxLength: 1000,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Ulasan (opsional)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Nanti'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, (rating, comment.text.trim())),
              child: const Text('Kirim ulasan'),
            ),
          ],
        ),
      ),
    );
    comment.dispose();
    if (result == null || !mounted) return;
    setState(() => _working = true);
    try {
      await widget.api.submitReview(
        widget.bookingId,
        rating: result.$1,
        comment: result.$2.isEmpty ? null : result.$2,
      );
      await _load();
      if (mounted) _message(context, 'Terima kasih sudah berbagi ulasan!');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Ulasan gagal dikirim: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<bool> _openUrl(String? value) async {
    if (value == null || value.isEmpty) return false;
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) return false;
    final opened = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!opened) {
      if (mounted) {
        _message(context, 'Tidak dapat membuka tautan.', error: true);
      }
    }
    return opened;
  }

  Future<void> _openLocation(String? location) async {
    final value = location?.trim();
    if (value == null || value.isEmpty) return;
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${Uri.encodeQueryComponent(value)}',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      _message(context, 'Google Maps tidak dapat dibuka.', error: true);
    }
  }

  Widget? _actionFor(Map<String, dynamic> booking) {
    final status = '${booking['status']}';
    final role = widget.user?['role'];
    if (role == 'client' &&
        ['pending_vendor', 'awaiting_dp'].contains(status) &&
        ('${booking['event_location'] ?? ''}'.trim().isEmpty ||
            '${booking['event_time'] ?? ''}'.trim().isEmpty)) {
      return FilledButton.icon(
        onPressed: _working ? null : () => _editEventDetails(booking),
        icon: const Icon(Icons.edit_location_alt_outlined),
        label: const Text('Lengkapi lokasi dan jam acara'),
      );
    }
    if (role == 'client' && status == 'pending_vendor') {
      return OutlinedButton.icon(
        onPressed: _working ? null : _cancelBooking,
        icon: const Icon(Icons.cancel_outlined),
        label: const Text('Batalkan permintaan'),
      );
    }
    if (role == 'vendor' && status == 'pending_vendor') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _working ? null : _rejectBooking,
              child: const Text('Tolak'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _working ? null : _acceptBooking,
              child: const Text('Terima booking'),
            ),
          ),
        ],
      );
    }
    if (role == 'client' && status == 'awaiting_dp') {
      final evidence = _paymentFor(booking, 'deposit');
      if (evidence['verification_status'] == 'pending') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Notice(
              message:
                  'Transaksi DP sudah dibuat. Lanjutkan pembayaran di Midtrans Sandbox.',
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _working ? null : () => _payWithMidtrans('deposit'),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Lanjutkan pembayaran Midtrans'),
            ),
          ],
        );
      }
      if (evidence['verification_status'] == 'rejected') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Notice(
              message:
                  'Bukti DP perlu diperbaiki: ${evidence['rejection_reason'] ?? 'silakan unggah ulang bukti yang jelas.'}',
              error: true,
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _working ? null : () => _submitPayment('deposit'),
              icon: const Icon(Icons.refresh),
              label: const Text('Kirim ulang bukti DP'),
            ),
          ],
        );
      }
      return FilledButton.icon(
        onPressed: _working ? null : () => _payWithMidtrans('deposit'),
        icon: const Icon(Icons.payment_outlined),
        label: Text(
          'Bayar DP via Midtrans · ${_money(booking['deposit_amount'])}',
        ),
      );
    }
    if (role == 'vendor' && status == 'booked') {
      return FilledButton.icon(
        onPressed: _working ? null : _confirmEvent,
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('Tandai dokumentasi selesai'),
      );
    }
    if (role == 'vendor' && status == 'event_confirmed') {
      return FilledButton.icon(
        onPressed: _working ? null : _sendPreview,
        icon: const Icon(Icons.link_outlined),
        label: const Text('Kirim preview ber-watermark'),
      );
    }
    if (role == 'client' && status == 'preview_submitted') {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _working ? null : _requestRevision,
              icon: const Icon(Icons.edit_note),
              label: const Text('Minta revisi'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: _working ? null : _approvePreview,
              icon: const Icon(Icons.thumb_up_alt_outlined),
              label: const Text('Setujui'),
            ),
          ),
        ],
      );
    }
    if (role == 'client' && status == 'awaiting_balance') {
      final evidence = _paymentFor(booking, 'balance');
      if (evidence['verification_status'] == 'pending') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Notice(
              message:
                  'Transaksi pelunasan sudah dibuat. Lanjutkan pembayaran di Midtrans Sandbox.',
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _working ? null : () => _payWithMidtrans('balance'),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Lanjutkan pembayaran Midtrans'),
            ),
          ],
        );
      }
      if (evidence['verification_status'] == 'rejected') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Notice(
              message:
                  'Bukti pelunasan perlu diperbaiki: ${evidence['rejection_reason'] ?? 'silakan unggah ulang.'}',
              error: true,
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _working ? null : () => _submitPayment('balance'),
              icon: const Icon(Icons.refresh),
              label: const Text('Kirim ulang bukti'),
            ),
          ],
        );
      }
      return FilledButton.icon(
        onPressed: _working ? null : () => _payWithMidtrans('balance'),
        icon: const Icon(Icons.payment_outlined),
        label: Text(
          'Bayar pelunasan via Midtrans · ${_money(booking['balance_amount'])}',
        ),
      );
    }
    if (role == 'vendor' && status == 'revision_requested') {
      return FilledButton.icon(
        onPressed: _working ? null : _sendPreview,
        icon: const Icon(Icons.edit_note),
        label: const Text('Kirim preview revisi'),
      );
    }
    if (role == 'client' &&
        status == 'completed' &&
        booking['review'] == null) {
      return OutlinedButton.icon(
        onPressed: _working ? null : _review,
        icon: const Icon(Icons.star_outline),
        label: const Text('Bagikan ulasan proyek'),
      );
    }
    return null;
  }

  Map<String, dynamic> _paymentFor(Map<String, dynamic> booking, String stage) {
    for (final payment in _list(booking['payments'])) {
      if (payment['stage'] == stage) return payment;
    }
    return {};
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;
    final vendor = _map(booking?['vendor']);
    final package = _map(booking?['package']);
    final client = _map(booking?['client']);
    final timeline = _list(booking?['timeline']);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Detail proyek dokumentasi'),
        actions: [
          if (widget.user != null)
            IconButton(
              tooltip: 'Notifikasi',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      NotificationsScreen(api: widget.api, user: widget.user!),
                ),
              ),
              icon: const Icon(Icons.notifications_outlined),
            ),
        ],
      ),
      body: _loading && booking == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && booking == null
          ? _ErrorPanel(message: _error!, onRetry: _load)
          : booking == null
          ? const SizedBox.shrink()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${vendor['brand_name'] ?? 'Vendor'}',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${package['name'] ?? 'Paket'} · ${_dateLabel(booking['date'])}',
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Lokasi: ${booking['event_location'] ?? 'Belum diisi'}',
                            style: const TextStyle(color: _mutedInk),
                          ),
                          Text(
                            'Jam acara: ${booking['event_time'] ?? 'Belum diisi'}',
                            style: const TextStyle(color: _mutedInk),
                          ),
                          if ('${booking['event_location'] ?? ''}'
                              .trim()
                              .isNotEmpty)
                            TextButton.icon(
                              onPressed: () =>
                                  _openLocation('${booking['event_location']}'),
                              icon: const Icon(Icons.map_outlined, size: 17),
                              label: const Text('Buka lokasi di Google Maps'),
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                alignment: Alignment.centerLeft,
                              ),
                            ),
                          const SizedBox(height: 8),
                          _StatusBadge(status: '${booking['status']}'),
                          const SizedBox(height: 12),
                          _InvoiceSummary(invoice: _map(booking['invoice'])),
                          if (booking['expires_at'] != null &&
                              [
                                'pending_vendor',
                                'awaiting_dp',
                              ].contains(booking['status'])) ...[
                            const SizedBox(height: 6),
                            Text(
                              'Batas waktu: ${DateFormat('d MMM yyyy, HH:mm', 'id_ID').format(DateTime.parse('${booking['expires_at']}').toLocal())}',
                              style: const TextStyle(
                                color: _mutedInk,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          if (booking['revision_note'] != null) ...[
                            const SizedBox(height: 8),
                            _Notice(
                              message: 'Catatan: ${booking['revision_note']}',
                            ),
                          ],
                          if (widget.user?['role'] == 'vendor') ...[
                            const SizedBox(height: 6),
                            Text('Klien: ${client['name'] ?? '-'}'),
                          ],
                          const Divider(height: 24),
                          const Text(
                            'RINCIAN BIAYA PROYEK',
                            style: TextStyle(
                              color: _mutedInk,
                              fontSize: 11,
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: _SummaryAmount(
                                  label: 'DP 30%',
                                  amount: booking['deposit_amount'],
                                ),
                              ),
                              Expanded(
                                child: _SummaryAmount(
                                  label: 'Pelunasan 70%',
                                  amount: booking['balance_amount'],
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 24),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'Total paket',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                              Text(
                                _money(booking['total_amount']),
                                style: const TextStyle(
                                  color: _green,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _SecurePaymentCard(
                            total: booking['total_amount'],
                            deposit: booking['deposit_amount'],
                            balance: booking['balance_amount'],
                            fundsStatus: '${booking['funds_status'] ?? ''}',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tahapan proyek',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 12),
                          ...timeline.asMap().entries.map(
                            (entry) => _TimelineItem(
                              index: entry.key,
                              isLast: entry.key == timeline.length - 1,
                              label: '${entry.value['label']}',
                              completed: entry.value['completed'] == true,
                            ),
                          ),
                          if (_list(booking['history']).isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Riwayat aktivitas',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 8),
                                    ..._list(booking['history']).map(
                                      (item) => ListTile(
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        leading: const Icon(
                                          Icons.circle,
                                          size: 10,
                                          color: _gold,
                                        ),
                                        title: Text('${item['note']}'),
                                        subtitle: Text(
                                          item['created_at'] == null
                                              ? '${item['to_status']}'
                                              : '${item['to_status']} · ${DateFormat('d MMM, HH:mm', 'id_ID').format(DateTime.parse('${item['created_at']}').toLocal())}',
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (booking['preview_url'] != null)
                    Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.preview_outlined,
                          color: _green,
                        ),
                        title: const Text('Preview hasil dokumentasi'),
                        subtitle: const Text(
                          'Tautan preview ber-watermark dari vendor',
                        ),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () =>
                            _openUrl(booking['preview_url'] as String?),
                      ),
                    ),
                  if (booking['original_files_url'] != null)
                    Card(
                      child: ListTile(
                        leading: const Icon(
                          Icons.download_outlined,
                          color: _green,
                        ),
                        title: const Text('File asli siap diunduh'),
                        subtitle: const Text(
                          'Pelunasan selesai melalui Midtrans',
                        ),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () =>
                            _openUrl(booking['original_files_url'] as String?),
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (widget.user?['role'] == 'client')
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            api: widget.api,
                            vendorId: vendor['id'] as int,
                            vendorName: '${vendor['brand_name'] ?? 'Vendor'}',
                            user: widget.user!,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.chat_outlined),
                      label: const Text('Chat dengan vendor'),
                    ),
                  if (_actionFor(booking) case final action?) ...[
                    const SizedBox(height: 12),
                    action,
                  ],
                  if (_working) ...[
                    const SizedBox(height: 12),
                    const LinearProgressIndicator(),
                  ],
                  const SizedBox(height: 10),
                ],
              ),
            ),
    );
  }
}

class _SecurePaymentCard extends StatelessWidget {
  const _SecurePaymentCard({
    required this.total,
    required this.deposit,
    required this.balance,
    required this.fundsStatus,
  });

  final Object? total;
  final Object? deposit;
  final Object? balance;
  final String fundsStatus;

  @override
  Widget build(BuildContext context) {
    final status = fundsStatus == 'held'
        ? 'Dana ditahan dengan aman'
        : fundsStatus == 'transferred'
        ? 'Dana sudah diteruskan'
        : 'Dana belum diterima';
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFF0E6CC), Color(0xFFE5D4A9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFD4B875)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, color: _green, size: 18),
              const SizedBox(width: 7),
              const Expanded(
                child: Text(
                  'PEMBAYARAN AMAN',
                  style: TextStyle(
                    color: _green,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Text(
                'Escrow simulasi',
                style: TextStyle(
                  color: _green.withValues(alpha: .7),
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            width: 106,
            height: 106,
            decoration: const BoxDecoration(
              color: Color(0xFFE9DDBD),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.lock_rounded, color: _green, size: 58),
          ),
          const SizedBox(height: 8),
          Text(
            status,
            style: const TextStyle(color: _green, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 14),
          _PaymentLine(label: 'Total paket', value: _money(total), bold: true),
          const SizedBox(height: 5),
          _PaymentLine(label: 'DP 30%', value: _money(deposit)),
          const SizedBox(height: 5),
          _PaymentLine(label: 'Sisa 70%', value: _money(balance), bold: true),
        ],
      ),
    );
  }
}

class _PaymentLine extends StatelessWidget {
  const _PaymentLine({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      color: _green,
      fontSize: 12,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
    );
    return Row(
      children: [
        Expanded(child: Text(label, style: style)),
        Text(value, style: style),
      ],
    );
  }
}

class _VendorStatCard extends StatelessWidget {
  const _VendorStatCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(icon, color: _gold),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: _mutedInk),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvoiceSummary extends StatelessWidget {
  const _InvoiceSummary({required this.invoice});

  final Map<String, dynamic> invoice;

  @override
  Widget build(BuildContext context) {
    if (invoice.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_outlined, size: 18, color: _gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Ringkasan invoice',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  '${invoice['number'] ?? '-'}',
                  style: const TextStyle(fontSize: 11, color: _mutedInk),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Total transaksi: ${_money(invoice['gross_amount'])}'),
            Text(
              'Status dana: ${invoice['payment_status'] ?? 'belum diterima'}',
            ),
            if (invoice['vendor_net_amount'] != null)
              Text(
                'Pendapatan bersih vendor: ${_money(invoice['vendor_net_amount'])}',
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final completed = status == 'completed' || status == 'booked';
    final rejected = status == 'rejected' || status == 'expired';
    final color = completed
        ? _green
        : rejected
        ? const Color(0xFF9A4D3D)
        : _mutedInk;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: completed
            ? const Color(0xFFE5EBDD)
            : rejected
            ? const Color(0xFFF4E2DC)
            : const Color(0xFFE9E2D2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        _statusLabel(status),
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SummaryAmount extends StatelessWidget {
  const _SummaryAmount({required this.label, required this.amount});

  final String label;
  final Object? amount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _mutedInk, fontSize: 12)),
        const SizedBox(height: 3),
        Text(
          _money(amount),
          style: const TextStyle(color: _green, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _TimelineItem extends StatelessWidget {
  const _TimelineItem({
    required this.index,
    required this.isLast,
    required this.label,
    required this.completed,
  });

  final int index;
  final bool isLast;
  final String label;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: SizedBox(
        height: 58,
        child: Row(
          children: [
            SizedBox(
              width: 30,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  if (!isLast)
                    Positioned(
                      top: 28,
                      bottom: 0,
                      child: Container(
                        width: 2,
                        color: const Color(0xFFE2D4B5),
                      ),
                    ),
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: completed ? _green : const Color(0xFFE9E2D2),
                    ),
                    child: Text(
                      '${index + 1}',
                      style: TextStyle(
                        color: completed ? Colors.white : _mutedInk,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: completed ? _green : _mutedInk,
                    fontWeight: completed ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
            if (completed)
              const Text(
                'Selesai',
                style: TextStyle(
                  color: _green,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _statusLabel(String status) => switch (status) {
  'pending_vendor' => 'Menunggu konfirmasi vendor',
  'awaiting_dp' => 'Menunggu pembayaran DP',
  'booked' => 'DP diverifikasi · dana ditahan (simulasi)',
  'event_confirmed' => 'Hari H dikonfirmasi',
  'preview_submitted' => 'Preview menunggu persetujuan',
  'revision_requested' => 'Menunggu revisi vendor',
  'awaiting_balance' => 'Menunggu pelunasan',
  'completed' => 'Selesai · file asli tersedia',
  'rejected' => 'Permintaan ditolak',
  'cancelled' => 'Booking dibatalkan',
  'expired' => 'Booking kedaluwarsa',
  _ => status,
};

class ChatInboxScreen extends StatefulWidget {
  const ChatInboxScreen({required this.api, required this.user, super.key});

  final ApiClient api;
  final Map<String, dynamic> user;

  @override
  State<ChatInboxScreen> createState() => _ChatInboxScreenState();
}

class _ChatInboxScreenState extends State<ChatInboxScreen> {
  List<Map<String, dynamic>> _conversations = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final conversations = await widget.api.chatInbox();
      if (mounted) setState(() => _conversations = conversations);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Pesan tidak dapat dimuat: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pesan masuk')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? _ErrorPanel(message: _error!, onRetry: _load)
          : _conversations.isEmpty
          ? const Center(child: Text('Belum ada percakapan.'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: _conversations.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final conversation = _conversations[index];
                  final peer = widget.user['role'] == 'vendor'
                      ? _map(conversation['client'])
                      : _map(conversation['vendor']);
                  final unread = conversation['unread_count'] as int? ?? 0;
                  return Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.person_outline),
                      ),
                      title: Text('${peer['name'] ?? 'Pengguna'}'),
                      subtitle: Text(
                        widget.user['role'] == 'vendor'
                            ? 'Klien menghubungi kamu'
                            : 'Percakapan dengan vendor',
                      ),
                      trailing: unread > 0
                          ? Badge(label: Text('$unread'))
                          : const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ChatScreen(
                            api: widget.api,
                            vendorId: _map(conversation['vendor'])['id'] as int,
                            vendorName: '${peer['name'] ?? 'Percakapan'}',
                            user: widget.user,
                            conversationId: conversation['id'] as int,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    required this.api,
    required this.vendorId,
    required this.vendorName,
    required this.user,
    this.conversationId,
    super.key,
  });

  final ApiClient api;
  final int vendorId;
  final String vendorName;
  final Map<String, dynamic> user;
  final int? conversationId;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _message = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  @override
  void dispose() {
    _message.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    try {
      final response = widget.conversationId == null
          ? await widget.api.chat(widget.vendorId)
          : await widget.api.chatConversation(widget.conversationId!);
      if (!mounted) return;
      setState(() => _messages = _list(response['data']));
      _scrollToBottom();
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Chat tidak dapat dimuat: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final body = _message.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final sent = widget.conversationId == null
          ? await widget.api.sendChatMessage(
              vendorId: widget.vendorId,
              body: body,
            )
          : await widget.api.sendConversationMessage(
              conversationId: widget.conversationId!,
              body: body,
            );
      if (!mounted) return;
      setState(() {
        _messages = [..._messages, sent];
        _message.clear();
      });
      _scrollToBottom();
    } on ApiException catch (error) {
      if (mounted) _messageError(error.message);
    } catch (error) {
      if (mounted) _messageError('Pesan gagal dikirim: $error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _messageError(String text) {
    _showMessage(ScaffoldMessenger.of(context), text, error: true);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final userId = widget.user['id'];
    return Scaffold(
      appBar: AppBar(title: Text(widget.vendorName)),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? _ErrorPanel(message: _error!, onRetry: _loadMessages)
                : _messages.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada pesan. Mulai percakapan dengan vendor.',
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final item = _messages[index];
                      final mine = item['sender_id'] == userId;
                      return Align(
                        alignment: mine
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 320),
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: mine ? _green : const Color(0xFFE9E2D2),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '${item['body']}',
                            style: TextStyle(
                              color: mine ? Colors.white : _green,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _message,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: const InputDecoration(
                        hintText: 'Tulis pesan...',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send),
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

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    required this.api,
    required this.onUserChanged,
    this.popOnSuccess = true,
    super.key,
  });

  final ApiClient api;
  final ValueChanged<Map<String, dynamic>> onUserChanged;
  final bool popOnSuccess;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  rive.File? _teddyFile;
  rive.RiveWidgetController? _teddyController;
  rive.BooleanInput? _teddyFocus;
  rive.NumberInput? _teddyLook;
  rive.BooleanInput? _teddyPrivateField;
  rive.BooleanInput? _teddyPrivateFieldShow;
  rive.TriggerInput? _teddySuccess;
  rive.TriggerInput? _teddyFail;
  bool _register = false;
  bool _working = false;
  bool _obscurePassword = true;
  String _role = 'client';
  String? _error;
  String? _teddyError;

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(_syncTeddyFocus);
    _passwordFocus.addListener(_syncTeddyFocus);
    // Rive parsing is relatively expensive. Let the first frame render before
    // loading it so the login screen becomes responsive immediately.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadTeddy();
    });
  }

  @override
  void dispose() {
    _emailFocus
      ..removeListener(_syncTeddyFocus)
      ..dispose();
    _passwordFocus
      ..removeListener(_syncTeddyFocus)
      ..dispose();
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _disposeTeddyInputs();
    _teddyController?.dispose();
    _teddyFile?.dispose();
    super.dispose();
  }

  void _disposeTeddyInputs({
    rive.BooleanInput? focus,
    rive.NumberInput? look,
    rive.BooleanInput? privateField,
    rive.BooleanInput? privateFieldShow,
    rive.TriggerInput? success,
    rive.TriggerInput? fail,
  }) {
    (focus ?? _teddyFocus)?.dispose();
    (look ?? _teddyLook)?.dispose();
    (privateField ?? _teddyPrivateField)?.dispose();
    (privateFieldShow ?? _teddyPrivateFieldShow)?.dispose();
    (success ?? _teddySuccess)?.dispose();
    (fail ?? _teddyFail)?.dispose();
  }

  Future<void> _loadTeddy() async {
    rive.File? file;
    rive.RiveWidgetController? controller;
    rive.BooleanInput? focus;
    rive.NumberInput? look;
    rive.BooleanInput? privateField;
    rive.BooleanInput? privateFieldShow;
    rive.TriggerInput? success;
    rive.TriggerInput? fail;

    try {
      file = await rive.File.asset(
        'assets/animations/auth-teddy.riv',
        riveFactory: rive.Factory.rive,
      );
      if (file == null) throw StateError('File animasi tidak ditemukan.');
      controller = rive.RiveWidgetController(
        file,
        stateMachineSelector: rive.StateMachineSelector.byName('Login Machine'),
      );
      final stateMachine = controller.stateMachine;

      // The supplied animation exposes these controls as state machine inputs.
      // ignore: deprecated_member_use
      focus = stateMachine.boolean('isFocus');
      // ignore: deprecated_member_use
      look = stateMachine.number('numLook');
      // ignore: deprecated_member_use
      privateField = stateMachine.boolean('isPrivateField');
      // ignore: deprecated_member_use
      privateFieldShow = stateMachine.boolean('isPrivateFieldShow');
      // ignore: deprecated_member_use
      success = stateMachine.trigger('successTrigger');
      // ignore: deprecated_member_use
      fail = stateMachine.trigger('failTrigger');

      if (focus == null ||
          look == null ||
          privateField == null ||
          privateFieldShow == null ||
          success == null ||
          fail == null) {
        throw StateError('Kontrol animasi Teddy tidak lengkap.');
      }

      look.value = _email.text.length.toDouble();
      focus.value = _emailFocus.hasFocus || _passwordFocus.hasFocus;
      privateField.value = _passwordFocus.hasFocus;
      privateFieldShow.value = _passwordFocus.hasFocus && !_obscurePassword;

      if (!mounted) {
        _disposeTeddyInputs(
          focus: focus,
          look: look,
          privateField: privateField,
          privateFieldShow: privateFieldShow,
          success: success,
          fail: fail,
        );
        controller.dispose();
        file.dispose();
        return;
      }

      setState(() {
        _teddyFile = file;
        _teddyController = controller;
        _teddyFocus = focus;
        _teddyLook = look;
        _teddyPrivateField = privateField;
        _teddyPrivateFieldShow = privateFieldShow;
        _teddySuccess = success;
        _teddyFail = fail;
      });
    } catch (error) {
      _disposeTeddyInputs(
        focus: focus,
        look: look,
        privateField: privateField,
        privateFieldShow: privateFieldShow,
        success: success,
        fail: fail,
      );
      controller?.dispose();
      file?.dispose();
      if (mounted) {
        setState(() => _teddyError = 'Animasi Teddy gagal dimuat: $error');
      }
    }
  }

  void _syncTeddyFocus() {
    final passwordFocused = _passwordFocus.hasFocus;
    _teddyFocus?.value = passwordFocused || _emailFocus.hasFocus;
    _teddyPrivateField?.value = passwordFocused;
    _teddyPrivateFieldShow?.value = passwordFocused && !_obscurePassword;
  }

  void _setTeddyLook(String value) {
    _teddyLook?.value = value.length.toDouble();
  }

  Widget _teddyAnimation() {
    final error = _teddyError;
    if (error != null) return _Notice(message: error, error: true);

    final controller = _teddyController;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return rive.RiveWidget(controller: controller, fit: rive.Fit.contain);
  }

  void _togglePasswordVisibility() {
    setState(() => _obscurePassword = !_obscurePassword);
    _syncTeddyFocus();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final user = _register
          ? await widget.api.register(
              name: _name.text.trim(),
              email: _email.text.trim(),
              password: _password.text,
              role: _role,
            )
          : await widget.api.login(
              email: _email.text.trim(),
              password: _password.text,
            );
      _teddySuccess?.fire();
      widget.onUserChanged(user);
      if (mounted && widget.popOnSuccess) Navigator.pop(context, true);
    } on ApiException catch (error) {
      _teddyFail?.fire();
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      _teddyFail?.fire();
      if (mounted) {
        setState(() => _error = 'Tidak dapat terhubung ke server: $error');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _openSupportLink(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      _message(context, 'Tidak dapat membuka tautan bantuan.', error: true);
    }
  }

  Widget _supportLinks() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          'Butuh Bantuan?',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Hubungi melalui WhatsApp',
              onPressed: () =>
                  _openSupportLink(Uri.https('wa.me', '/62887753114053')),
              icon: Image.asset(
                'assets/brand/whatsapp.png',
                width: 26,
                height: 26,
              ),
            ),
            IconButton(
              tooltip: 'Instagram abdi.ghalih',
              onPressed: () => _openSupportLink(
                Uri.https('www.instagram.com', '/abdi.ghalih'),
              ),
              icon: Image.asset(
                'assets/brand/instagram.png',
                width: 26,
                height: 26,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 240, child: _teddyAnimation()),
                  Text(
                    _register ? 'Daftar' : 'Masuk',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 28,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 4,
                    children: [
                      Text(
                        _register ? 'Sudah punya akun?' : 'Belum punya akun?',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      TextButton(
                        onPressed: _working
                            ? null
                            : () => setState(() {
                                _register = !_register;
                                _error = null;
                              }),
                        style: TextButton.styleFrom(
                          foregroundColor: _green,
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: Text(_register ? 'Masuk' : 'Daftar'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  if (_register) ...[
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama lengkap',
                        hintText: 'Masukkan nama lengkap',
                      ),
                      validator: (value) =>
                          (value == null || value.trim().isEmpty)
                          ? 'Nama wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Daftar sebagai',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: 'client',
                          label: Text('Klien'),
                          icon: Image.asset(
                            'assets/brand/user.png',
                            width: 20,
                            height: 20,
                          ),
                        ),
                        ButtonSegment(
                          value: 'vendor',
                          label: Text('Vendor'),
                          icon: Image.asset(
                            'assets/brand/crowd-of-users.png',
                            width: 20,
                            height: 20,
                          ),
                        ),
                      ],
                      selected: {_role},
                      onSelectionChanged: (selection) =>
                          setState(() => _role = selection.first),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'Email',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _email,
                    focusNode: _emailFocus,
                    onChanged: _setTeddyLook,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      hintText: 'Masukkan alamat email',
                    ),
                    validator: (value) {
                      if (value == null || !value.contains('@')) {
                        return 'Masukkan email yang valid.';
                      }
                      return null;
                    },
                  ),
                  if (!_register) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => PasswordResetRequestScreen(
                              api: widget.api,
                              initialEmail: _email.text.trim(),
                            ),
                          ),
                        ),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Lupa / Buat Kata Sandi'),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Kata sandi',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _password,
                      focusNode: _passwordFocus,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        hintText: 'Buat kata sandi (minimal 8 karakter)',
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Tampilkan kata sandi'
                              : 'Sembunyikan kata sandi',
                          onPressed: _togglePasswordVisibility,
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 8) {
                          return 'Kata sandi minimal 8 karakter.';
                        }
                        return null;
                      },
                    ),
                  ],
                  if (!_register) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Kata sandi',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (!_register)
                    TextFormField(
                      controller: _password,
                      focusNode: _passwordFocus,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        hintText: 'Masukkan kata sandi',
                        suffixIcon: IconButton(
                          tooltip: _obscurePassword
                              ? 'Tampilkan kata sandi'
                              : 'Sembunyikan kata sandi',
                          onPressed: _togglePasswordVisibility,
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.length < 8) {
                          return 'Kata sandi minimal 8 karakter.';
                        }
                        return null;
                      },
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _Notice(message: _error!, error: true),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _working ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(54),
                      shape: const StadiumBorder(),
                    ),
                    child: _working
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(_register ? 'Daftar' : 'Lanjut'),
                  ),
                  if (_register) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Gunakan email dan kata sandi untuk membuat akun LensaLoka.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  _supportLinks(),
                  if (_register) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Setiap orang hanya dapat memiliki 1 akun.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PasswordResetRequestScreen extends StatefulWidget {
  const PasswordResetRequestScreen({
    required this.api,
    this.initialEmail = '',
    super.key,
  });

  final ApiClient api;
  final String initialEmail;

  @override
  State<PasswordResetRequestScreen> createState() =>
      _PasswordResetRequestScreenState();
}

class _PasswordResetRequestScreenState
    extends State<PasswordResetRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _email = TextEditingController(
    text: widget.initialEmail,
  );
  bool _working = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _working = true;
      _error = null;
      _sent = false;
    });

    try {
      await widget.api.requestPasswordReset(email: _email.text.trim());
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat terhubung ke server: $error');
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Atur Ulang Kata Sandi')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Buat Ulang Kata Sandi',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Masukkan email akunmu. Jika terdaftar, kami akan mengirim tautan untuk membuat kata sandi baru.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 28),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      hintText: 'Masukkan alamat email akunmu',
                    ),
                    validator: (value) {
                      if (value == null || !value.contains('@')) {
                        return 'Masukkan email yang valid.';
                      }
                      return null;
                    },
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _Notice(message: _error!, error: true),
                  ],
                  if (_sent) ...[
                    const SizedBox(height: 12),
                    const _Notice(
                      message:
                          'Jika email terdaftar, tautan untuk membuat kata sandi baru akan dikirim. Periksa kotak masuk emailmu.',
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: _working ? null : _submit,
                    child: _working
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Kirim Tautan Reset'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    required this.api,
    required this.user,
    required this.onUserChanged,
    required this.onSignOut,
    required this.onSignIn,
    required this.chatUnreadCount,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic>? user;
  final ValueChanged<Map<String, dynamic>> onUserChanged;
  final Future<void> Function() onSignOut;
  final Future<bool> Function() onSignIn;
  final int chatUnreadCount;

  @override
  Widget build(BuildContext context) {
    final account = user;
    return Scaffold(
      appBar: AppBar(
        title: Text(account?['role'] == 'vendor' ? 'Akun Vendor' : 'Akun'),
        actions: [
          IconButton(
            tooltip: 'Notifikasi',
            onPressed: () async {
              if (account == null) {
                if (!await onSignIn() || !context.mounted) return;
                return;
              }
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => NotificationsScreen(api: api, user: account),
                ),
              );
            },
            icon: const Icon(Icons.notifications_outlined),
          ),
          if (account?['role'] == 'vendor') ...[
            IconButton(
              tooltip: 'Pesan',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ChatInboxScreen(api: api, user: account!),
                ),
              ),
              icon: Badge(
                isLabelVisible: chatUnreadCount > 0,
                label: Text('$chatUnreadCount'),
                child: const Icon(Icons.chat_bubble_outline),
              ),
            ),
          ],
        ],
      ),
      body: account == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.person_outline, size: 56, color: _green),
                    const SizedBox(height: 14),
                    Text(
                      'Gabung di LensaLoka',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Masuk atau daftar sebagai Klien dan Vendor untuk mulai menggunakan layanan.',
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: onSignIn,
                      child: const Text('Masuk atau daftar'),
                    ),
                  ],
                ),
              ),
            )
          : account['role'] == 'vendor'
          ? VendorManagementScreen(
              api: api,
              user: account,
              onSignOut: onSignOut,
              onUserChanged: onUserChanged,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
              children: [
                _AccountHeroCard(
                  api: api,
                  user: account,
                  roleLabel: 'Akun Klien',
                  subtitle: '${account['email'] ?? ''}',
                  onPhotoTap: () =>
                      _pickAndUploadProfilePhoto(context, api, onUserChanged),
                  primaryLabel: 'Edit profil',
                  onPrimary: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ClientProfileEditScreen(
                        api: api,
                        user: account,
                        onUserChanged: onUserChanged,
                      ),
                    ),
                  ),
                  secondaryLabel: 'Pesan masuk',
                  onSecondary: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ChatInboxScreen(api: api, user: account),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE9E2D2),
                          child: Icon(Icons.logout, color: _green),
                        ),
                        title: const Text(
                          'Keluar',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: const Text(
                          'Keluar dari akun di perangkat ini',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _confirmSignOut(context, onSignOut),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _AccountHeroCard extends StatelessWidget {
  const _AccountHeroCard({
    required this.api,
    required this.user,
    required this.roleLabel,
    required this.subtitle,
    required this.onPhotoTap,
    required this.primaryLabel,
    required this.onPrimary,
    required this.secondaryLabel,
    required this.onSecondary,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final String roleLabel;
  final String subtitle;
  final VoidCallback onPhotoTap;
  final String primaryLabel;
  final VoidCallback onPrimary;
  final String secondaryLabel;
  final VoidCallback onSecondary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1F3028), Color(0xFF405540)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x241F3028),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                children: [
                  _ProfileAvatar(api: api, user: user, radius: 38),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: _gold,
                      shape: const CircleBorder(),
                      child: IconButton(
                        tooltip: 'Ganti foto profil',
                        onPressed: onPhotoTap,
                        constraints: const BoxConstraints.tightFor(
                          width: 34,
                          height: 34,
                        ),
                        padding: EdgeInsets.zero,
                        icon: const Icon(
                          Icons.camera_alt_outlined,
                          size: 18,
                          color: _green,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0x33FFFFFF),
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Text(
                        roleLabel,
                        style: const TextStyle(
                          color: Color(0xFFF2D58A),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${user['name'] ?? 'Pengguna LensaLoka'}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: _paper,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFE4E0D5),
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onPrimary,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(primaryLabel),
                  style: FilledButton.styleFrom(
                    backgroundColor: _paper,
                    foregroundColor: _green,
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSecondary,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: Text(secondaryLabel),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _paper,
                    side: const BorderSide(color: Color(0x66FFFFFF)),
                    minimumSize: const Size.fromHeight(44),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({
    required this.api,
    required this.user,
    required this.radius,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final name = '${user['name'] ?? ''}'.trim();
    final photoUri = api.resolveMediaUrl(user['profile_photo_url']);
    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFFE9E2D2),
      child: Text(
        name.isEmpty ? 'L' : name.characters.first.toUpperCase(),
        style: TextStyle(
          fontSize: radius * 0.7,
          color: _green,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
    if (photoUri == null ||
        !const {'http', 'https'}.contains(photoUri.scheme)) {
      return fallback;
    }
    return ClipOval(
      child: Image.network(
        photoUri.toString(),
        width: radius * 2,
        height: radius * 2,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

Future<void> _pickAndUploadProfilePhoto(
  BuildContext context,
  ApiClient api,
  ValueChanged<Map<String, dynamic>> onUserChanged,
) async {
  try {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (image == null || !context.mounted) return;
    final updatedUser = await api.uploadProfilePhoto(image);
    onUserChanged(updatedUser);
    if (context.mounted) _message(context, 'Foto profil berhasil diperbarui.');
  } on ApiException catch (error) {
    if (context.mounted) _message(context, error.message, error: true);
  } catch (error) {
    if (context.mounted) {
      _message(context, 'Foto profil gagal diunggah: $error', error: true);
    }
  }
}

class ClientProfileEditScreen extends StatefulWidget {
  const ClientProfileEditScreen({
    required this.api,
    required this.user,
    required this.onUserChanged,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final ValueChanged<Map<String, dynamic>> onUserChanged;

  @override
  State<ClientProfileEditScreen> createState() =>
      _ClientProfileEditScreenState();
}

class _ClientProfileEditScreenState extends State<ClientProfileEditScreen> {
  late final _name = TextEditingController(
    text: '${widget.user['name'] ?? ''}',
  );
  late Map<String, dynamic> _user = Map<String, dynamic>.from(widget.user);
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _updateUser(Map<String, dynamic> user) {
    setState(() => _user = user);
    widget.onUserChanged(user);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final user = await widget.api.updateProfile(_name.text.trim());
      widget.onUserChanged(user);
      if (mounted) {
        _message(context, 'Profil berhasil diperbarui.');
        Navigator.pop(context);
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Profil gagal disimpan: $error', error: true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profil klien')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: Column(
              children: [
                _ProfileAvatar(api: widget.api, user: _user, radius: 54),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () => _pickAndUploadProfilePhoto(
                    context,
                    widget.api,
                    _updateUser,
                  ),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Ganti foto profil'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Informasi akun',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        labelText: 'Nama lengkap',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Nama lengkap wajib diisi.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      initialValue: '${widget.user['email'] ?? ''}',
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                        helperText: 'Email akun tidak dapat diubah di sini.',
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                        _saving ? 'Menyimpan...' : 'Simpan perubahan',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VendorProfileEditScreen extends StatefulWidget {
  const VendorProfileEditScreen({
    required this.api,
    required this.user,
    required this.onUserChanged,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final ValueChanged<Map<String, dynamic>> onUserChanged;

  @override
  State<VendorProfileEditScreen> createState() =>
      _VendorProfileEditScreenState();
}

class _VendorProfileEditScreenState extends State<VendorProfileEditScreen> {
  late final TextEditingController _brand = TextEditingController(
    text: '${widget.user['brand_name'] ?? ''}',
  );
  late final TextEditingController _city = TextEditingController(
    text: '${widget.user['city'] ?? ''}',
  );
  late final TextEditingController _whatsapp = TextEditingController(
    text: '${widget.user['whatsapp'] ?? ''}',
  );
  late String _category = _categories.contains(widget.user['specialization'])
      ? '${widget.user['specialization']}'
      : _categories.first;
  final _caption = TextEditingController();
  String _portfolioCategory = _categories.first;
  List<Map<String, dynamic>> _packages = [];
  List<Map<String, dynamic>> _portfolio = [];
  List<Map<String, dynamic>> _slots = [];
  DateTime _calendarMonth = DateTime.now();
  bool _saving = false;

  @override
  void dispose() {
    _brand.dispose();
    _city.dispose();
    _whatsapp.dispose();
    _caption.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadExtras();
  }

  Future<void> _loadExtras() async {
    try {
      final vendor = await widget.api.vendor(widget.user['id'] as int);
      final slots = await widget.api.calendar(
        widget.user['id'] as int,
        _calendarMonth,
      );
      if (mounted) {
        setState(() {
          _packages = _list(vendor['packages']);
          _portfolio = _list(vendor['portfolio']);
          _slots = slots;
        });
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  Future<void> _editPackage([Map<String, dynamic>? package]) async {
    final name = TextEditingController(text: '${package?['name'] ?? ''}');
    final description = TextEditingController(
      text: '${package?['description'] ?? ''}',
    );
    final price = TextEditingController(text: '${package?['price'] ?? ''}');
    final hours = TextEditingController(
      text: '${package?['duration_hours'] ?? 4}',
    );
    final photos = TextEditingController(
      text: '${package?['photo_count'] ?? 0}',
    );
    final videos = TextEditingController(
      text: '${package?['video_count'] ?? 0}',
    );
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          package == null ? 'Tambah paket harga' : 'Ubah paket harga',
        ),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama paket'),
              ),
              TextField(
                controller: description,
                decoration: const InputDecoration(labelText: 'Deskripsi'),
              ),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga (Rp)'),
              ),
              TextField(
                controller: hours,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Durasi (jam)'),
              ),
              TextField(
                controller: photos,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah foto'),
              ),
              TextField(
                controller: videos,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah video'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'name': name.text.trim(),
              'description': description.text.trim(),
              'price': price.text.trim(),
              'duration_hours': hours.text.trim(),
              'photo_count': photos.text.trim(),
              'video_count': videos.text.trim(),
            }),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    name.dispose();
    description.dispose();
    price.dispose();
    hours.dispose();
    photos.dispose();
    videos.dispose();
    if (values == null || !mounted) return;
    try {
      final data = {
        ...values,
        'price': int.tryParse(values['price']!) ?? 0,
        'duration_hours': int.tryParse(values['duration_hours']!) ?? 0,
        'photo_count': int.tryParse(values['photo_count']!) ?? 0,
        'video_count': int.tryParse(values['video_count']!) ?? 0,
      };
      if (package == null) {
        await widget.api.createPackage(data);
      } else {
        await widget.api.updatePackage(package['id'] as int, data);
      }
      await _loadExtras();
      if (mounted) _message(context, 'Paket berhasil disimpan.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  Future<void> _deletePackage(int id) async {
    try {
      await widget.api.deletePackage(id);
      await _loadExtras();
      if (mounted) _message(context, 'Paket berhasil dihapus.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  Future<void> _addPortfolio() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (image == null) return;
    try {
      await widget.api.uploadPortfolio(
        image,
        _caption.text.trim(),
        _portfolioCategory,
      );
      _caption.clear();
      await _loadExtras();
      if (mounted) _message(context, 'Karya berhasil diunggah.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  Future<void> _blockDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    try {
      await widget.api.blockDate(date);
      await _loadExtras();
      if (mounted) _message(context, 'Tanggal berhasil diblokir.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  Future<void> _unblockDate(DateTime date) async {
    try {
      await widget.api.unblockDate(date);
      await _loadExtras();
      if (mounted) _message(context, 'Blokir tanggal dibuka.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  bool _slotStatus(DateTime date, String status) => _slots.any((slot) {
    final slotDate = DateTime.parse('${slot['date']}');
    return isSameDay(slotDate, date) && slot['status'] == status;
  });

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final user = await widget.api.updateVendorProfile({
        'brand_name': _brand.text.trim(),
        'city': _city.text.trim(),
        'specialization': _category,
        'whatsapp': _whatsapp.text.trim(),
      });
      widget.onUserChanged(user);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit profil vendor')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const _Notice(
            message:
                'Perubahan profil akan langsung diproses untuk verifikasi otomatis.',
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _brand,
            decoration: const InputDecoration(labelText: 'Nama brand'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _city,
            decoration: const InputDecoration(labelText: 'Kota domisili'),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Spesialisasi'),
            items: _categories
                .map(
                  (category) =>
                      DropdownMenuItem(value: category, child: Text(category)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _category = value);
            },
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _whatsapp,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Nomor WhatsApp'),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Menyimpan...' : 'Simpan profil'),
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Paket harga',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        onPressed: _editPackage,
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: _green,
                        ),
                      ),
                    ],
                  ),
                  if (_packages.isEmpty)
                    const Text('Belum ada paket harga.')
                  else
                    ..._packages.map(
                      (package) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${package['name']}'),
                        subtitle: Text(
                          '${_money(package['price'])} · ${package['duration_hours']} jam',
                        ),
                        trailing: Wrap(
                          children: [
                            IconButton(
                              onPressed: () => _editPackage(package),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              onPressed: () =>
                                  _deletePackage(package['id'] as int),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Portfolio',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addPortfolio,
                        icon: const Icon(Icons.upload_outlined),
                        label: const Text('Tambah'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: _caption,
                    decoration: const InputDecoration(
                      labelText: 'Caption karya',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _portfolioCategory,
                    decoration: const InputDecoration(
                      labelText: 'Kategori karya',
                    ),
                    items: _categories
                        .map(
                          (category) => DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _portfolioCategory = value);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  Text('${_portfolio.length} karya tampil di profil vendor.'),
                  if (_portfolio.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _PortfolioGrid(api: widget.api, items: _portfolio),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ketersediaan tanggal',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Blokir tanggal',
                        onPressed: _blockDate,
                        icon: const Icon(
                          Icons.event_busy_outlined,
                          color: _green,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Ketuk tanggal yang diblokir untuk membukanya kembali.',
                  ),
                  const SizedBox(height: 8),
                  _AvailabilityCalendar(
                    focusedDay: _calendarMonth,
                    selectedDay: null,
                    unavailable: (day) =>
                        _slotStatus(day, 'blocked') ||
                        _slotStatus(day, 'booked'),
                    onPageChanged: (day) async {
                      setState(() => _calendarMonth = day);
                      await _loadExtras();
                    },
                    onDaySelected: (date, _) {
                      if (_slotStatus(date, 'blocked')) {
                        _unblockDate(date);
                      }
                    },
                    allowUnavailableSelection: true,
                  ),
                  const SizedBox(height: 8),
                  const _CalendarLegend(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class VendorManagementScreen extends StatefulWidget {
  const VendorManagementScreen({
    required this.api,
    required this.user,
    required this.onSignOut,
    required this.onUserChanged,
    super.key,
  });

  final ApiClient api;
  final Map<String, dynamic> user;
  final Future<void> Function() onSignOut;
  final ValueChanged<Map<String, dynamic>> onUserChanged;

  @override
  State<VendorManagementScreen> createState() => _VendorManagementScreenState();
}

class _VendorManagementScreenState extends State<VendorManagementScreen> {
  final bool _showDashboardTools = false;
  final _caption = TextEditingController();
  String _portfolioCategory = _categories.first;
  List<Map<String, dynamic>> _packages = [];
  List<Map<String, dynamic>> _portfolio = [];
  List<Map<String, dynamic>> _slots = [];
  List<Map<String, dynamic>> _bookings = [];
  List<Map<String, dynamic>> _reviews = [];
  bool? _isVerified;
  double _averageRating = 0;
  int _reviewCount = 0;
  DateTime? _premiumUntil;
  DateTime _calendarMonth = DateTime.now();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadVendor();
  }

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _editProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VendorProfileEditScreen(
          api: widget.api,
          user: widget.user,
          onUserChanged: widget.onUserChanged,
        ),
      ),
    );
  }

  Future<void> _openChatInbox() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatInboxScreen(api: widget.api, user: widget.user),
      ),
    );
  }

  Future<void> _loadVendor() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vendor = await widget.api.vendor(widget.user['id'] as int);
      final slots = await widget.api.calendar(
        widget.user['id'] as int,
        _calendarMonth,
      );
      final bookings = await widget.api.bookings();
      final reviewResponse = await widget.api.vendorReviews(
        widget.user['id'] as int,
      );
      if (mounted) {
        setState(() {
          _packages = _list(vendor['packages']);
          _portfolio = _list(vendor['portfolio']);
          _slots = slots;
          _bookings = bookings;
          _reviews = _list(reviewResponse['data']);
          _isVerified = vendor['vendor_verified_at'] != null;
          _averageRating =
              (reviewResponse['average_rating'] as num?)?.toDouble() ?? 0;
          _reviewCount =
              (reviewResponse['reviews_count'] as num?)?.toInt() ?? 0;
          _premiumUntil = DateTime.tryParse('${vendor['premium_until'] ?? ''}');
        });
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Tidak dapat memuat data vendor: $error');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _buyPremium() async {
    try {
      final payment = await widget.api.createPremiumPayment();
      final url = Uri.tryParse('${payment['redirect_url'] ?? ''}');
      if (url == null ||
          !await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw const ApiException(
          'Tautan pembayaran premium tidak tersedia.',
          500,
        );
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  void _showPremiumInfo() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.workspace_premium, color: _gold),
            SizedBox(width: 8),
            Text('Premium Vendor'),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Rp 99.000 / 30 hari',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 14),
            Text('Manfaat yang kamu dapatkan:'),
            SizedBox(height: 8),
            Text('Lencana Premium Vendor tampil di marketplace.'),
            Text('Profil mendapat prioritas pada hasil pencarian.'),
            Text('Pelanggan lebih mudah menemukan layanan Anda.'),
            Text('Status aktif diperbarui setelah pembayaran Midtrans.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
          if (_premiumUntil == null)
            FilledButton(
              onPressed: () {
                Navigator.pop(context);
                _buyPremium();
              },
              child: const Text('Aktifkan sekarang'),
            ),
        ],
      ),
    );
  }

  Future<void> _editPackage([Map<String, dynamic>? package]) async {
    final name = TextEditingController(text: '${package?['name'] ?? ''}');
    final description = TextEditingController(
      text: '${package?['description'] ?? ''}',
    );
    final price = TextEditingController(text: '${package?['price'] ?? ''}');
    final hours = TextEditingController(
      text: '${package?['duration_hours'] ?? 4}',
    );
    final photos = TextEditingController(
      text: '${package?['photo_count'] ?? 0}',
    );
    final videos = TextEditingController(
      text: '${package?['video_count'] ?? 0}',
    );
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          package == null ? 'Tambah paket harga' : 'Ubah paket harga',
        ),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Nama paket'),
              ),
              TextField(
                controller: description,
                decoration: const InputDecoration(labelText: 'Deskripsi'),
              ),
              TextField(
                controller: price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga (Rp)'),
              ),
              TextField(
                controller: hours,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Durasi (jam)'),
              ),
              TextField(
                controller: photos,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah foto'),
              ),
              TextField(
                controller: videos,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah video'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, {
              'name': name.text.trim(),
              'description': description.text.trim(),
              'price': price.text.trim(),
              'duration_hours': hours.text.trim(),
              'photo_count': photos.text.trim(),
              'video_count': videos.text.trim(),
            }),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (values == null || !mounted) {
      name.dispose();
      description.dispose();
      price.dispose();
      hours.dispose();
      photos.dispose();
      videos.dispose();
      return;
    }
    try {
      final packageData = {
        ...values,
        'price': int.tryParse(values['price']!) ?? 0,
        'duration_hours': int.tryParse(values['duration_hours']!) ?? 0,
        'photo_count': int.tryParse(values['photo_count']!) ?? 0,
        'video_count': int.tryParse(values['video_count']!) ?? 0,
      };
      if (package == null) {
        await widget.api.createPackage(packageData);
      } else {
        await widget.api.updatePackage(package['id'] as int, packageData);
      }
      await _loadVendor();
      if (mounted) {
        _message(
          context,
          package == null
              ? 'Paket berhasil ditambahkan.'
              : 'Paket berhasil diperbarui.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Paket gagal disimpan: $error', error: true);
      }
    } finally {
      name.dispose();
      description.dispose();
      price.dispose();
      hours.dispose();
      photos.dispose();
      videos.dispose();
    }
  }

  Future<void> _deletePackage(int id) async {
    try {
      await widget.api.deletePackage(id);
      await _loadVendor();
      if (mounted) _message(context, 'Paket berhasil dihapus.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Paket gagal dihapus: $error', error: true);
      }
    }
  }

  Future<void> _addPortfolio() async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (image == null) return;
    try {
      await widget.api.uploadPortfolio(
        image,
        _caption.text.trim(),
        _portfolioCategory,
      );
      _caption.clear();
      await _loadVendor();
      if (mounted) _message(context, 'Karya berhasil diunggah.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Karya gagal diunggah: $error', error: true);
      }
    }
  }

  Future<void> _blockDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 730)),
    );
    if (date == null || !mounted) return;
    try {
      await widget.api.blockDate(date);
      await _loadVendor();
      if (mounted) {
        _message(
          context,
          'Tanggal ${_dateLabel(date.toIso8601String())} diblokir.',
        );
      }
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Tidak dapat memblokir tanggal: $error', error: true);
      }
    }
  }

  Future<void> _unblockDate(DateTime date) async {
    try {
      await widget.api.unblockDate(date);
      await _loadVendor();
      if (mounted) _message(context, 'Blokir tanggal dibuka.');
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    } catch (error) {
      if (mounted) {
        _message(context, 'Tidak dapat membuka blokir: $error', error: true);
      }
    }
  }

  bool _slotStatus(DateTime date, String status) => _slots.any((slot) {
    final slotDate = DateTime.parse('${slot['date']}');
    return isSameDay(slotDate, date) && slot['status'] == status;
  });

  List<Map<String, dynamic>> _upcomingBookings() {
    final today = DateUtils.dateOnly(DateTime.now());
    final upcoming =
        _bookings.where((booking) {
          if ([
            'completed',
            'rejected',
            'expired',
          ].contains(booking['status'])) {
            return false;
          }
          final date = DateTime.tryParse('${booking['date']}');
          return date != null && !DateUtils.dateOnly(date).isBefore(today);
        }).toList()..sort(
          (a, b) => DateTime.parse(
            '${a['date']}',
          ).compareTo(DateTime.parse('${b['date']}')),
        );
    return upcoming.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final completedBookings = _bookings.where(
      (booking) => booking['status'] == 'completed',
    );
    final totalRevenue = completedBookings.fold<int>(
      0,
      (total, booking) =>
          total +
          ((booking['vendor_net_amount'] as num?)?.toInt() ??
              ((booking['total_amount'] as num?)?.toInt() ?? 0) -
                  (((booking['total_amount'] as num?)?.toInt() ?? 0) *
                      ((booking['platform_commission_percent'] as num?)
                              ?.toInt() ??
                          5) ~/
                      100)),
    );
    final rating = _averageRating.toStringAsFixed(1);
    final upcomingBookings = _upcomingBookings();

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        _AccountHeroCard(
          api: widget.api,
          user: widget.user,
          roleLabel: 'Profil Bisnis',
          subtitle: [
            if ('${widget.user['brand_name'] ?? ''}'.trim().isNotEmpty)
              '${widget.user['brand_name']}',
            if ('${widget.user['specialization'] ?? ''}'.trim().isNotEmpty)
              _categoryLabels['${widget.user['specialization']}'] ??
                  '${widget.user['specialization']}',
            if ('${widget.user['city'] ?? ''}'.trim().isNotEmpty)
              '${widget.user['city']}',
          ].join(' · '),
          onPhotoTap: () => _pickAndUploadProfilePhoto(
            context,
            widget.api,
            widget.onUserChanged,
          ),
          primaryLabel: 'Edit profil',
          onPrimary: _editProfile,
          secondaryLabel: 'Pesan masuk',
          onSecondary: _openChatInbox,
        ),
        const SizedBox(height: 14),
        if (_isVerified == false)
          const _Notice(
            message:
                'Lengkapi profil, minimal satu paket, dan satu karya portfolio. Verifikasi akan berjalan otomatis.',
          ),
        if (_premiumUntil == null)
          OutlinedButton.icon(
            onPressed: _showPremiumInfo,
            icon: const Icon(Icons.workspace_premium_outlined),
            label: const Text('Aktifkan Premium Vendor · Rp 99.000 / 30 hari'),
          ),
        if (_premiumUntil != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.workspace_premium, color: _gold),
              title: const Text(
                'Premium Vendor aktif',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                'Prioritas pencarian aktif sampai ${DateFormat('d MMM yyyy', 'id_ID').format(_premiumUntil!.toLocal())}',
              ),
              trailing: IconButton(
                icon: const Icon(Icons.info_outline),
                onPressed: _showPremiumInfo,
              ),
            ),
          ),
        Row(
          children: [
            Expanded(
              child: _VendorStatCard(
                icon: Icons.mark_email_unread_outlined,
                label: 'Menunggu respons',
                value: _bookings
                    .where((booking) => booking['status'] == 'pending_vendor')
                    .length
                    .toString(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _VendorStatCard(
                icon: Icons.work_outline,
                label: 'Proyek berjalan',
                value: _bookings
                    .where(
                      (booking) => ![
                        'completed',
                        'rejected',
                        'expired',
                      ].contains(booking['status']),
                    )
                    .length
                    .toString(),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _VendorStatCard(
                icon: Icons.payments_outlined,
                label: 'Pendapatan selesai',
                value: _money(totalRevenue),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _VendorStatCard(
                icon: Icons.star_outline,
                label: 'Rating · $_reviewCount ulasan',
                value: rating,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_error != null) _Notice(message: _error!, error: true),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Jadwal dokumentasi mendatang',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (upcomingBookings.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Belum ada sesi pemotretan yang dijadwalkan.'),
                  )
                else
                  ...upcomingBookings.map((booking) {
                    final client = _map(booking['client']);
                    final package = _map(booking['package']);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: const Color(0xFFE9E2D2),
                        child: Icon(
                          Icons.calendar_month_outlined,
                          color: _green,
                        ),
                      ),
                      title: Text(
                        '${client['name'] ?? 'Klien'}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${_dateLabel(booking['date'])} · ${package['name'] ?? 'Paket'}',
                      ),
                      trailing: _StatusBadge(status: '${booking['status']}'),
                    );
                  }),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Performa profil dan ulasan klien',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const Icon(Icons.star, color: _gold, size: 18),
                    const SizedBox(width: 4),
                    Text(
                      '$rating / 5',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_reviews.isEmpty)
                  const Text('Ulasan klien akan muncul setelah proyek selesai.')
                else
                  ..._reviews
                      .take(2)
                      .map((review) => _ReviewCard(review: review)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_showDashboardTools)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Paket dokumentasi',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        onPressed: _editPackage,
                        icon: const Icon(
                          Icons.add_circle_outline,
                          color: _green,
                        ),
                        tooltip: 'Tambah paket',
                      ),
                    ],
                  ),
                  if (_packages.isEmpty)
                    const Text(
                      'Belum ada paket. Tambahkan harga dan detail layanan.',
                    )
                  else
                    ..._packages.map(
                      (package) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${package['name']}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${_money(package['price'])} · ${package['duration_hours']} jam',
                        ),
                        trailing: Wrap(
                          spacing: 2,
                          children: [
                            IconButton(
                              onPressed: () => _editPackage(package),
                              icon: const Icon(Icons.edit_outlined),
                              tooltip: 'Ubah paket',
                            ),
                            IconButton(
                              onPressed: () =>
                                  _deletePackage(package['id'] as int),
                              icon: const Icon(Icons.delete_outline),
                              tooltip: 'Hapus paket',
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_showDashboardTools)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Karya portofolio',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _addPortfolio,
                        icon: const Icon(Icons.upload_outlined),
                        label: const Text('Tambah'),
                      ),
                    ],
                  ),
                  TextField(
                    controller: _caption,
                    decoration: const InputDecoration(
                      labelText: 'Caption karya',
                    ),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: _portfolioCategory,
                    decoration: const InputDecoration(
                      labelText: 'Kategori karya',
                    ),
                    items: _categories
                        .map(
                          (category) => DropdownMenuItem(
                            value: category,
                            child: Text(category),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _portfolioCategory = value);
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  if (_portfolio.isEmpty)
                    const Text('Belum ada karya yang diunggah.')
                  else ...[
                    Text(
                      '${_portfolio.length} karya tampil di profil publikmu.',
                    ),
                    const SizedBox(height: 12),
                    _PortfolioGrid(api: widget.api, items: _portfolio),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        if (_showDashboardTools)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ketersediaan jadwal pemotretan',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Blokir hari libur',
                        onPressed: _blockDate,
                        icon: const Icon(
                          Icons.event_busy_outlined,
                          color: _green,
                        ),
                      ),
                    ],
                  ),
                  const Text(
                    'Pilih kalender bulanan. Tanggal terisi tidak bisa dibuka blokirnya.',
                  ),
                  const SizedBox(height: 8),
                  _AvailabilityCalendar(
                    focusedDay: _calendarMonth,
                    selectedDay: null,
                    unavailable: (day) =>
                        _slotStatus(day, 'blocked') ||
                        _slotStatus(day, 'booked'),
                    onPageChanged: (day) async {
                      final messenger = ScaffoldMessenger.of(context);
                      setState(() => _calendarMonth = day);
                      try {
                        final slots = await widget.api.calendar(
                          widget.user['id'] as int,
                          day,
                        );
                        if (mounted) setState(() => _slots = slots);
                      } on ApiException catch (error) {
                        if (!mounted) return;
                        _showMessage(messenger, error.message, error: true);
                      }
                    },
                    onDaySelected: (date, focused) {
                      if (_slotStatus(date, 'blocked')) {
                        _unblockDate(date);
                      } else if (_slotStatus(date, 'booked')) {
                        _message(
                          context,
                          'Tanggal ini sudah dipesan dan tidak dapat dibuka blokirnya.',
                        );
                      }
                    },
                    allowUnavailableSelection: true,
                  ),
                  const SizedBox(height: 8),
                  const _CalendarLegend(),
                  const SizedBox(height: 8),
                  const Text(
                    'Ketuk tanggal blokir untuk membuka blokir. Tanggal terpesan tidak dapat diubah.',
                  ),
                ],
              ),
            ),
          ),
        if (_loading) const LinearProgressIndicator(),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _confirmSignOut(context, widget.onSignOut),
          icon: const Icon(Icons.logout),
          label: const Text('Keluar'),
        ),
      ],
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({required this.api, required this.user, super.key});

  final ApiClient api;
  final Map<String, dynamic> user;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _notifications = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final inbox = await widget.api.notificationInbox();
      if (mounted) {
        setState(() => _notifications = _list(inbox['data']));
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Notifikasi gagal dimuat: $error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> notification) async {
    final id = notification['id'] as int;
    if (notification['read_at'] == null) {
      try {
        await widget.api.markNotificationRead(id);
        if (mounted) {
          setState(() {
            notification['read_at'] = DateTime.now().toIso8601String();
          });
        }
      } on ApiException catch (error) {
        if (mounted) _message(context, error.message, error: true);
        return;
      }
    }

    final bookingId = notification['booking_id'];
    if (bookingId is! int || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BookingDetailScreen(
          api: widget.api,
          bookingId: bookingId,
          user: widget.user,
        ),
      ),
    );
    await _load();
  }

  Future<void> _markAllRead() async {
    try {
      await widget.api.markAllNotificationsRead();
      await _load();
    } on ApiException catch (error) {
      if (mounted) _message(context, error.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadCount = _notifications
        .where((notification) => notification['read_at'] == null)
        .length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi'),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: _markAllRead,
              child: const Text('Tandai dibaca'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading && _notifications.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _error != null && _notifications.isEmpty
            ? _ErrorPanel(message: _error!, onRetry: _load)
            : _notifications.isEmpty
            ? ListView(
                children: const [
                  _EmptyPanel(
                    icon: Icons.notifications_none,
                    title: 'Belum ada kabar',
                    subtitle:
                        'Update booking dan pembayaran akan muncul di sini.',
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: _notifications.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final notification = _notifications[index];
                  final unread = notification['read_at'] == null;
                  return Card(
                    child: ListTile(
                      onTap: () => _open(notification),
                      leading: CircleAvatar(
                        backgroundColor: unread
                            ? const Color(0xFFE7D9B6)
                            : const Color(0xFFE9E2D2),
                        child: Icon(
                          unread
                              ? Icons.notifications_active_outlined
                              : Icons.notifications_none,
                          color: _green,
                        ),
                      ),
                      title: Text(
                        '${notification['title']}',
                        style: TextStyle(
                          fontWeight: unread
                              ? FontWeight.w800
                              : FontWeight.w600,
                        ),
                      ),
                      subtitle: Text('${notification['body']}'),
                      trailing: unread
                          ? const Icon(Icons.circle, size: 9, color: _gold)
                          : null,
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _PaymentMethodSheet extends StatefulWidget {
  const _PaymentMethodSheet({required this.stage, required this.amount});

  final String stage;
  final Object? amount;

  @override
  State<_PaymentMethodSheet> createState() => _PaymentMethodSheetState();
}

class _PaymentMethodSheetState extends State<_PaymentMethodSheet> {
  String _method = 'bank_transfer';

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.stage == 'deposit' ? 'Bayar uang muka' : 'Bayar pelunasan',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              _money(widget.amount),
              style: const TextStyle(
                color: _green,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const _Notice(
              message:
                  'Demo transfer: unggah bukti untuk diperiksa admin. Dana tidak ditarik otomatis.',
            ),
            const SizedBox(height: 10),
            _PaymentMethodOption(
              value: 'bank_transfer',
              selected: _method == 'bank_transfer',
              icon: Icons.account_balance_outlined,
              title: 'Transfer bank',
              subtitle: 'Pilih bank saat mengatur transfer di aplikasi bank.',
              onTap: () => setState(() => _method = 'bank_transfer'),
            ),
            const SizedBox(height: 8),
            _PaymentMethodOption(
              value: 'ewallet',
              selected: _method == 'ewallet',
              icon: Icons.account_balance_wallet_outlined,
              title: 'E-wallet',
              subtitle:
                  'Metode dicatat untuk simulasi; tidak ada pembayaran otomatis.',
              onTap: () => setState(() => _method = 'ewallet'),
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.pop(context, _method),
              child: const Text('Lanjut pilih bukti'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentMethodOption extends StatelessWidget {
  const _PaymentMethodOption({
    required this.value,
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String value;
  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(icon, color: _gold),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(subtitle),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? _green : _mutedInk,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        avatar: Icon(icon, size: 16),
        selected: selected,
        onSelected: (_) => onTap(),
        selectedColor: const Color(0xFFE7D9B6),
        backgroundColor: _paper,
        labelStyle: TextStyle(
          color: selected ? _green : Colors.black87,
          fontWeight: FontWeight.w600,
        ),
        side: BorderSide(color: selected ? _gold : const Color(0xFFE2D4B5)),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message, this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error ? Colors.red.shade50 : const Color(0xFFE9E9DE);
    final foreground = error ? Colors.red.shade900 : _green;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(message, style: TextStyle(color: foreground)),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            size: 42,
            color: Colors.redAccent,
          ),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Coba lagi'),
          ),
        ],
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 18),
      child: Column(
        children: [
          Icon(icon, size: 42, color: _green),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w800),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(subtitle, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
