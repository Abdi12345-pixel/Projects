import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:mobile/api_client.dart';
import 'package:mobile/screens.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApiClient extends ApiClient {
  _FakeApiClient() : super(baseUrl: 'http://127.0.0.1:8000/api');

  String lastCategory = '';
  List<Map<String, dynamic>> bookingResults = [];
  Map<String, dynamic> vendorResult = {};
  List<Map<String, dynamic>> reviewResults = [];
  String? updatedProfileName;

  @override
  Future<Map<String, dynamic>> updateProfile(String name) async {
    updatedProfileName = name;
    return {
      'id': 3,
      'name': name,
      'email': 'client@example.test',
      'role': 'client',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> vendors({
    String search = '',
    String category = '',
    String city = '',
    String sort = '',
  }) async {
    lastCategory = category;
    return [
      {
        'id': 1,
        'brand_name': 'Nusa Visual',
        'city': 'Bandung',
        'specialization': category.isEmpty ? 'Wedding' : category,
        'portfolio_count': 4,
        'packages': [
          {'price': 850000},
        ],
        'portfolio': [],
      },
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> bookings() async => bookingResults;

  @override
  Future<Map<String, dynamic>> vendor(int id) async => vendorResult;

  @override
  Future<List<Map<String, dynamic>>> calendar(
    int vendorId,
    DateTime month,
  ) async => [];

  @override
  Future<Map<String, dynamic>> vendorReviews(int id) async => {
    'data': reviewResults,
    'average_rating': 4.5,
    'reviews_count': reviewResults.length,
  };
}

void main() {
  test('profile image URLs use the configured API host', () {
    final api = ApiClient(baseUrl: 'http://10.0.2.2:8000/api');
    addTearDown(api.dispose);

    expect(
      api
          .resolveMediaUrl(
            'http://127.0.0.1:8000/storage/profile-photos/avatar.png',
          )
          .toString(),
      'http://10.0.2.2:8000/storage/profile-photos/avatar.png',
    );
    expect(
      api.resolveMediaUrl('/storage/profile-photos/avatar.png').toString(),
      'http://10.0.2.2:8000/storage/profile-photos/avatar.png',
    );
  });

  testWidgets('auth screen switches to registration and offers support links', (
    tester,
  ) async {
    final api = ApiClient();
    addTearDown(api.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(api: api, onUserChanged: (_) {}),
      ),
    );

    expect(find.text('Masuk'), findsOneWidget);
    expect(find.byTooltip('Hubungi melalui WhatsApp'), findsOneWidget);
    expect(find.byTooltip('Instagram abdi.ghalih'), findsOneWidget);

    await tester.tap(find.text('Daftar'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Daftar'), findsNWidgets(2));
    expect(find.text('Nama lengkap'), findsOneWidget);
    expect(find.text('Daftar sebagai'), findsOneWidget);
    expect(find.text('Klien'), findsOneWidget);
    expect(find.text('Vendor'), findsOneWidget);
    expect(
      find.image(const AssetImage('assets/brand/user.png')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/brand/crowd-of-users.png')),
      findsOneWidget,
    );
  });

  testWidgets('forgot password opens the reset-link request screen', (
    tester,
  ) async {
    final api = ApiClient();
    addTearDown(api.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(api: api, onUserChanged: (_) {}),
      ),
    );
    await tester.enterText(
      find.byType(TextFormField).first,
      'client@example.test',
    );
    tester
        .widget<TextButton>(
          find.widgetWithText(TextButton, 'Lupa / Buat Kata Sandi'),
        )
        .onPressed!
        .call();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Buat Ulang Kata Sandi'), findsOneWidget);
    expect(find.text('Kirim Tautan Reset'), findsOneWidget);
    expect(find.text('client@example.test'), findsOneWidget);
  });

  testWidgets('client account opens profile editor and saves the name', (
    tester,
  ) async {
    final api = _FakeApiClient();
    addTearDown(api.dispose);
    Map<String, dynamic>? updatedUser;

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          api: api,
          user: {
            'id': 3,
            'name': 'Nadia',
            'email': 'client@example.test',
            'role': 'client',
          },
          onUserChanged: (user) => updatedUser = user,
          onSignOut: () async {},
          onSignIn: () async => true,
          chatUnreadCount: 0,
        ),
      ),
    );

    expect(find.text('Akun Klien'), findsOneWidget);
    expect(find.byTooltip('Ganti foto profil'), findsOneWidget);
    await tester.tap(find.text('Edit profil').first);
    await tester.pumpAndSettle();

    expect(find.text('Edit profil klien'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Nadia Putri');
    await tester.tap(find.text('Simpan perubahan'));
    await tester.pumpAndSettle();

    expect(api.updatedProfileName, 'Nadia Putri');
    expect(updatedUser?['name'], 'Nadia Putri');
  });

  testWidgets('vendor account shows the branded profile header', (
    tester,
  ) async {
    final api = _FakeApiClient()
      ..vendorResult = {'packages': [], 'portfolio': []};
    addTearDown(api.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          api: api,
          user: {
            'id': 8,
            'name': 'Alya',
            'email': 'vendor@example.test',
            'role': 'vendor',
            'brand_name': 'Ruang Cerita',
            'city': 'Bandung',
            'specialization': 'Wedding',
          },
          onUserChanged: (_) {},
          onSignOut: () async {},
          onSignIn: () async => true,
          chatUnreadCount: 0,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Akun Vendor'), findsOneWidget);
    expect(find.text('Ruang Cerita · Pernikahan · Bandung'), findsOneWidget);
    expect(find.byTooltip('Ganti foto profil'), findsOneWidget);
    expect(find.text('Menunggu respons'), findsOneWidget);
  });

  testWidgets('marketplace filters vendors and toggles favorites', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = _FakeApiClient();

    await tester.pumpWidget(
      MaterialApp(
        home: MarketplaceScreen(
          api: api,
          user: null,
          requireLogin: () async => false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('lensaloka-logo')), findsOneWidget);
    expect(find.text('Nusa Visual'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Pernikahan'));
    await tester.pumpAndSettle();

    expect(api.lastCategory, 'Wedding');
    expect(find.text('Nusa Visual'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Simpan ke favorit'));
    await tester.pumpAndSettle();
    tester
        .widget<FilterChip>(find.widgetWithText(FilterChip, 'Tersimpan'))
        .onSelected!(true);
    await tester.pumpAndSettle();
    expect(find.text('Nusa Visual'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Hapus dari favorit'));
    await tester.tap(find.byTooltip('Hapus dari favorit'));
    await tester.pumpAndSettle();
    expect(find.text('Belum menemukan vendor yang cocok'), findsOneWidget);
  });

  testWidgets('vendor empty bookings shows a centered next step', (
    tester,
  ) async {
    final api = _FakeApiClient();
    int? selectedTab;

    await tester.pumpWidget(
      MaterialApp(
        home: BookingsScreen(
          api: api,
          user: {'id': 2, 'role': 'vendor'},
          onNavigate: (index) => selectedTab = index,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Belum ada permintaan proyek'), findsOneWidget);
    expect(find.text('Lengkapi profil dan paket'), findsOneWidget);

    await tester.tap(find.text('Lengkapi profil dan paket'));
    expect(selectedTab, 2);
  });

  testWidgets('vendor dashboard summarizes revenue, schedule, and reviews', (
    tester,
  ) async {
    await initializeDateFormatting('id_ID');
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = _FakeApiClient()
      ..vendorResult = {
        'vendor_verified_at': '2026-12-14T10:00:00Z',
        'packages': [],
        'portfolio': [],
      }
      ..bookingResults = [
        {
          'id': 1,
          'status': 'completed',
          'date': '2026-11-22',
          'total_amount': 250000,
          'client': {'name': 'Nadia'},
          'package': {'name': 'Wedding Intimate'},
        },
        {
          'id': 2,
          'status': 'booked',
          'date': '2099-12-20',
          'total_amount': 500000,
          'client': {'name': 'Bima'},
          'package': {'name': 'Event Highlights'},
        },
      ]
      ..reviewResults = [
        {'rating': 5, 'client_name': 'Nadia', 'comment': 'Hasilnya memuaskan.'},
      ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VendorManagementScreen(
            api: api,
            user: {
              'id': 2,
              'name': 'Alya',
              'role': 'vendor',
              'brand_name': 'Ruang Cerita',
              'city': 'Bandung',
              'specialization': 'Wedding',
              'whatsapp': '+628123456789',
            },
            onSignOut: () async {},
            onUserChanged: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pendapatan selesai'), findsOneWidget);
    expect(find.text('Rp 237.500'), findsOneWidget);
    expect(find.text('Jadwal dokumentasi mendatang'), findsOneWidget);
    expect(find.textContaining('Event Highlights'), findsOneWidget);
    expect(find.text('Performa profil dan ulasan klien'), findsOneWidget);
    expect(find.text('Hasilnya memuaskan.'), findsOneWidget);
  });
}
