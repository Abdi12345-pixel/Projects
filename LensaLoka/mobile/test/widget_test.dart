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
    await tester.tap(find.widgetWithText(FilterChip, 'Favorit'));
    await tester.pumpAndSettle();
    expect(find.text('Nusa Visual'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Hapus dari favorit'));
    await tester.tap(find.byTooltip('Hapus dari favorit'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada vendor di sini'), findsOneWidget);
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

    expect(find.text('Belum ada pesanan masuk'), findsOneWidget);
    expect(find.text('Rapikan profil & paket'), findsOneWidget);

    await tester.tap(find.text('Rapikan profil & paket'));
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
            onUserChanged: (_) {},
            onSignOut: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pendapatan selesai'), findsOneWidget);
    expect(find.text('Rp 250.000'), findsOneWidget);
    expect(find.text('Jadwal pekerjaan'), findsOneWidget);
    expect(find.textContaining('Event Highlights'), findsOneWidget);
    expect(find.text('Rating dan ulasan'), findsOneWidget);
    expect(find.text('Hasilnya memuaskan.'), findsOneWidget);
  });
}
