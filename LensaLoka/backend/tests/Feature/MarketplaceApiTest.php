<?php

namespace Tests\Feature;

use App\Models\Booking;
use App\Models\PaymentEvidence;
use App\Models\User;
use App\Models\UserReport;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Carbon;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class MarketplaceApiTest extends TestCase
{
    use RefreshDatabase;

    public function test_registration_assigns_a_client_or_vendor_role(): void
    {
        $response = $this->postJson('/api/auth/register', [
            'name' => 'Nadia Client',
            'email' => 'nadia@example.test',
            'password' => 'password-123',
            'role' => 'client',
        ]);

        $response->assertCreated()
            ->assertJsonPath('user.role', 'client')
            ->assertJsonStructure(['user' => ['id', 'email', 'role'], 'token']);

        $this->assertDatabaseHas('users', ['email' => 'nadia@example.test', 'role' => 'client']);
    }

    public function test_admin_role_cannot_be_created_through_mobile_registration(): void
    {
        $this->postJson('/api/auth/register', [
            'name' => 'Admin',
            'email' => 'admin@example.test',
            'password' => 'password-123',
            'role' => 'admin',
        ])->assertUnprocessable();
    }

    public function test_client_cannot_manage_vendor_packages(): void
    {
        $client = User::factory()->create(['role' => 'client']);

        $this->actingAs($client)
            ->postJson('/api/vendor/packages', [
                'name' => 'Paket foto',
                'price' => 1000000,
                'duration_hours' => 4,
            ])
            ->assertForbidden();
    }

    public function test_vendor_exploration_supports_category_and_city_search(): void
    {
        User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
            'brand_name' => 'Ruang Cerita',
            'city' => 'Bandung',
            'specialization' => 'Wedding',
        ]);
        User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
            'brand_name' => 'Senja Visual',
            'city' => 'Jakarta',
            'specialization' => 'Event',
        ]);

        $this->getJson('/api/vendors?category=Wedding&search=Bandung')
            ->assertOk()
            ->assertJsonCount(1, 'data')
            ->assertJsonPath('data.0.brand_name', 'Ruang Cerita');
    }

    public function test_unverified_vendor_is_hidden_and_cannot_be_booked(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'brand_name' => 'Vendor Baru',
            'city' => 'Bandung',
            'specialization' => 'Wedding',
            'whatsapp' => '+628123456789',
        ]);
        $package = $vendor->packages()->create([
            'name' => 'Paket foto',
            'price' => 1000000,
            'duration_hours' => 4,
        ]);

        $this->getJson('/api/vendors')
            ->assertOk()
            ->assertJsonCount(0, 'data');
        $this->actingAs($client)
            ->postJson("/api/vendors/{$vendor->id}/bookings", [
                'package_id' => $package->id,
                'date' => '2099-12-20',
                'event_location' => 'Gedung Serbaguna Bandung',
                'event_time' => '10:00',
            ])
            ->assertStatus(409)
            ->assertJsonPath('message', 'Vendor belum diverifikasi admin.');
    }

    public function test_vendor_blocked_dates_cannot_be_booked_by_a_client(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
        ]);
        $package = $vendor->packages()->create([
            'name' => 'Paket foto',
            'price' => 1000000,
            'duration_hours' => 4,
            'photo_count' => 100,
            'video_count' => 0,
        ]);

        $this->actingAs($vendor)->postJson('/api/vendor/calendar/blocks', [
            'date' => '2099-12-20',
        ])->assertCreated();

        $this->actingAs($client)->postJson("/api/vendors/{$vendor->id}/bookings", [
            'package_id' => $package->id,
            'date' => '2099-12-20',
            'event_location' => 'Gedung Serbaguna Bandung',
            'event_time' => '10:00',
        ])->assertStatus(409);

        $this->getJson("/api/vendors/{$vendor->id}/calendar?month=2099-12")
            ->assertOk()
            ->assertJsonPath('data.0.status', 'blocked');
    }

    public function test_booking_locks_a_vendor_date_and_runs_through_the_milestones(): void
    {
        Storage::fake('local');

        $client = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
            'brand_name' => 'Ruang Cerita',
            'city' => 'Bandung',
            'specialization' => 'Wedding',
            'whatsapp' => '+628123456789',
        ]);
        $package = $vendor->packages()->create([
            'name' => 'Wedding Intimate',
            'description' => 'Dokumentasi acara',
            'price' => 1000000,
            'duration_hours' => 6,
            'photo_count' => 200,
            'video_count' => 1,
        ]);

        $bookingResponse = $this->actingAs($client)->postJson("/api/vendors/{$vendor->id}/bookings", [
            'package_id' => $package->id,
            'date' => '2099-12-15',
            'event_location' => 'Gedung Serbaguna Bandung',
            'event_time' => '10:00',
        ]);

        $bookingResponse->assertCreated()
            ->assertJsonPath('data.status', 'pending_vendor')
            ->assertJsonPath('data.deposit_amount', 300000);

        $bookingId = $bookingResponse->json('data.id');

        $this->actingAs($client)->postJson("/api/vendors/{$vendor->id}/bookings", [
            'package_id' => $package->id,
            'date' => '2099-12-15',
            'event_location' => 'Gedung Serbaguna Bandung',
            'event_time' => '10:00',
        ])->assertStatus(409);

        $this->actingAs($vendor)->postJson("/api/bookings/{$bookingId}/accept")
            ->assertOk()
            ->assertJsonPath('data.status', 'awaiting_dp');

        $this->actingAs($client)->post("/api/bookings/{$bookingId}/payments", [
            'stage' => 'deposit',
            'transfer_method' => 'bank_transfer',
            'proof' => UploadedFile::fake()->create('deposit.pdf', 10, 'application/pdf'),
        ])->assertCreated();

        $this->assertDatabaseHas('payment_evidence', [
            'booking_id' => $bookingId,
            'stage' => 'deposit',
            'verification_status' => 'pending',
        ]);
        $this->assertDatabaseHas('bookings', [
            'id' => $bookingId,
            'status' => 'awaiting_dp',
            'funds_status' => 'not_received',
        ]);

        $admin = User::factory()->create(['role' => 'admin']);
        $depositEvidence = PaymentEvidence::where('booking_id', $bookingId)
            ->where('stage', 'deposit')
            ->firstOrFail();
        $this->actingAs($admin)
            ->post("/admin/payments/{$depositEvidence->id}/approve")
            ->assertRedirect();

        $this->assertDatabaseHas('bookings', [
            'id' => $bookingId,
            'status' => 'booked',
            'funds_status' => 'held',
        ]);

        $this->actingAs($client)->post("/api/bookings/{$bookingId}/payments", [
            'stage' => 'deposit',
            'transfer_method' => 'bank_transfer',
            'proof' => UploadedFile::fake()->create('duplicate.pdf', 10, 'application/pdf'),
        ])->assertStatus(409);

        $this->actingAs($vendor)->postJson("/api/bookings/{$bookingId}/confirm-event")
            ->assertOk()
            ->assertJsonPath('data.status', 'event_confirmed');

        $this->actingAs($vendor)->postJson("/api/bookings/{$bookingId}/preview", [
            'preview_url' => 'https://drive.google.com/preview',
            'original_files_url' => 'https://drive.google.com/originals',
        ])->assertOk()
            ->assertJsonPath('data.status', 'preview_submitted');

        $this->actingAs($client)->getJson("/api/bookings/{$bookingId}")
            ->assertOk()
            ->assertJsonPath('data.original_files_url', null);

        $this->actingAs($client)->postJson("/api/bookings/{$bookingId}/approve-preview")
            ->assertOk()
            ->assertJsonPath('data.status', 'awaiting_balance');

        $this->actingAs($client)->post("/api/bookings/{$bookingId}/payments", [
            'stage' => 'balance',
            'transfer_method' => 'ewallet',
            'proof' => UploadedFile::fake()->create('balance.pdf', 10, 'application/pdf'),
        ])->assertCreated();

        $balanceEvidence = PaymentEvidence::where('booking_id', $bookingId)
            ->where('stage', 'balance')
            ->firstOrFail();
        $this->actingAs($admin)
            ->post("/admin/payments/{$balanceEvidence->id}/approve")
            ->assertRedirect();

        $this->actingAs($client)->getJson("/api/bookings/{$bookingId}")
            ->assertOk()
            ->assertJsonPath('data.status', 'completed')
            ->assertJsonPath('data.funds_status', 'transferred')
            ->assertJsonPath('data.original_files_url', 'https://drive.google.com/originals');

        $this->actingAs($client)->postJson("/api/bookings/{$bookingId}/review", [
            'rating' => 5,
            'comment' => 'Pengalaman menyenangkan.',
        ])->assertCreated()
            ->assertJsonPath('data.rating', 5);

        $this->actingAs($vendor)->getJson("/api/vendors/{$vendor->id}/reviews")
            ->assertOk()
            ->assertJsonPath('average_rating', 5);

        $this->actingAs($client)->getJson('/api/notifications')
            ->assertOk()
            ->assertJsonPath('unread_count', 5);
    }

    public function test_rejected_payment_proof_can_be_replaced_and_reverified(): void
    {
        Storage::fake('local');
        $client = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
        ]);
        $admin = User::factory()->create(['role' => 'admin']);
        $package = $vendor->packages()->create([
            'name' => 'Paket foto',
            'price' => 1000000,
            'duration_hours' => 4,
        ]);
        $bookingId = $this->actingAs($client)
            ->postJson("/api/vendors/{$vendor->id}/bookings", [
                'package_id' => $package->id,
                'date' => '2099-12-20',
                'event_location' => 'Gedung Serbaguna Bandung',
                'event_time' => '10:00',
            ])
            ->assertCreated()
            ->json('data.id');
        $this->actingAs($vendor)->postJson("/api/bookings/{$bookingId}/accept")->assertOk();

        $this->actingAs($client)->post("/api/bookings/{$bookingId}/payments", [
            'stage' => 'deposit',
            'transfer_method' => 'bank_transfer',
            'proof' => UploadedFile::fake()->create('deposit-first.pdf', 10, 'application/pdf'),
        ])->assertCreated();
        $evidence = PaymentEvidence::where('booking_id', $bookingId)->firstOrFail();
        $firstProofPath = $evidence->proof_path;

        $this->actingAs($client)
            ->get("/admin/payments/{$evidence->id}/proof")
            ->assertForbidden();
        $this->actingAs($admin)
            ->post("/admin/payments/{$evidence->id}/reject", [
                'reason' => 'Nominal pada bukti tidak terbaca.',
            ])
            ->assertRedirect();
        $this->assertDatabaseHas('payment_evidence', [
            'id' => $evidence->id,
            'verification_status' => 'rejected',
        ]);

        $this->actingAs($client)->post("/api/bookings/{$bookingId}/payments", [
            'stage' => 'deposit',
            'transfer_method' => 'ewallet',
            'proof' => UploadedFile::fake()->create('deposit-second.pdf', 12, 'application/pdf'),
        ])->assertCreated();
        $evidence->refresh();
        $this->assertSame('pending', $evidence->verification_status);
        Storage::disk('local')->assertMissing($firstProofPath);
        Storage::disk('local')->assertExists($evidence->proof_path);

        $this->actingAs($admin)
            ->post("/admin/payments/{$evidence->id}/approve")
            ->assertRedirect();
        $this->assertDatabaseHas('bookings', [
            'id' => $bookingId,
            'status' => 'booked',
            'funds_status' => 'held',
        ]);
    }

    public function test_rejected_booking_releases_the_date_for_another_client(): void
    {
        $client = User::factory()->create(['role' => 'client']);
        $anotherClient = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
        ]);
        $package = $vendor->packages()->create([
            'name' => 'Paket foto',
            'price' => 1000000,
            'duration_hours' => 4,
        ]);
        $date = '2099-12-20';

        $bookingId = $this->actingAs($client)
            ->postJson("/api/vendors/{$vendor->id}/bookings", [
                'package_id' => $package->id,
                'date' => $date,
                'event_location' => 'Gedung Serbaguna Bandung',
                'event_time' => '10:00',
            ])
            ->assertCreated()
            ->json('data.id');

        $this->actingAs($vendor)
            ->postJson("/api/bookings/{$bookingId}/reject", ['reason' => 'Jadwal penuh.'])
            ->assertOk()
            ->assertJsonPath('data.status', 'rejected')
            ->assertJsonPath('data.date', $date);

        $this->actingAs($anotherClient)
            ->postJson("/api/vendors/{$vendor->id}/bookings", [
                'package_id' => $package->id,
                'date' => $date,
                'event_location' => 'Gedung Serbaguna Bandung',
                'event_time' => '10:00',
            ])
            ->assertCreated()
            ->assertJsonPath('data.status', 'pending_vendor');
    }

    public function test_expired_unpaid_booking_releases_its_calendar_slot(): void
    {
        Carbon::setTestNow('2099-12-01 10:00:00');
        $client = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'vendor_verified_at' => now(),
        ]);
        $package = $vendor->packages()->create([
            'name' => 'Paket foto',
            'price' => 1000000,
            'duration_hours' => 4,
        ]);

        $bookingId = $this->actingAs($client)
            ->postJson("/api/vendors/{$vendor->id}/bookings", [
                'package_id' => $package->id,
                'date' => '2099-12-20',
                'event_location' => 'Gedung Serbaguna Bandung',
                'event_time' => '10:00',
            ])
            ->assertCreated()
            ->json('data.id');

        Booking::whereKey($bookingId)->update([
            'expires_at' => now()->subMinute(),
        ]);

        $this->artisan('bookings:expire-unpaid')->assertSuccessful();

        $this->assertDatabaseHas('bookings', [
            'id' => $bookingId,
            'status' => 'expired',
            'calendar_slot_id' => null,
        ]);

        $this->postJson("/api/vendors/{$vendor->id}/bookings", [
            'package_id' => $package->id,
            'date' => '2099-12-20',
            'event_location' => 'Gedung Serbaguna Bandung',
            'event_time' => '10:00',
        ])->assertCreated();

        Carbon::setTestNow();
    }

    public function test_admin_can_verify_vendors_moderate_portfolios_and_resolve_reports(): void
    {
        $admin = User::factory()->create(['role' => 'admin']);
        $reporter = User::factory()->create(['role' => 'client']);
        $vendor = User::factory()->create([
            'role' => 'vendor',
            'brand_name' => 'Ruang Cerita',
            'city' => 'Bandung',
            'specialization' => 'Wedding',
            'whatsapp' => '+628123456789',
        ]);
        $portfolio = $vendor->portfolioItems()->create([
            'image_path' => 'https://example.test/portfolio.jpg',
            'caption' => 'Karya pilihan',
            'category' => 'Wedding',
        ]);

        $this->actingAs($admin)->get('/admin/users')
            ->assertOk()
            ->assertSee('Ruang Cerita');
        $package = $vendor->packages()->create([
            'name' => 'Paket lengkap',
            'price' => 1000000,
            'duration_hours' => 4,
        ]);
        $this->actingAs($vendor)->putJson('/api/vendor/profile', [
            'brand_name' => 'Ruang Cerita',
            'city' => 'Bandung',
            'specialization' => 'Wedding',
            'whatsapp' => '+628123456789',
        ])->assertOk();
        $this->assertNotNull($vendor->fresh()->vendor_verified_at);
        $this->assertDatabaseHas('user_notifications', [
            'user_id' => $vendor->id,
            'title' => 'Profil vendor terverifikasi otomatis',
        ]);
        $this->getJson('/api/vendors')
            ->assertOk()
            ->assertJsonCount(1, 'data');

        $this->actingAs($admin)
            ->delete("/admin/portfolio/{$portfolio->id}")
            ->assertRedirect();
        $this->assertDatabaseMissing('portfolio_items', ['id' => $portfolio->id]);

        $this->actingAs($reporter)->postJson('/api/reports', [
            'reported_user_id' => $vendor->id,
            'category' => 'inappropriate_content',
            'description' => 'Mohon tinjau konten portofolio yang dilaporkan.',
        ])->assertCreated()
            ->assertJsonPath('data.status', 'open');

        $reportId = UserReport::firstOrFail()->id;
        $this->actingAs($admin)->get('/admin/reports')
            ->assertOk()
            ->assertSee('Pengaduan pengguna');
        $this->actingAs($admin)
            ->post("/admin/reports/{$reportId}/resolve", [
                'resolution_note' => 'Sudah ditinjau admin.',
            ])
            ->assertRedirect();
        $this->assertDatabaseHas('user_reports', [
            'id' => $reportId,
            'status' => 'resolved',
            'resolution_note' => 'Sudah ditinjau admin.',
        ]);
    }
}
