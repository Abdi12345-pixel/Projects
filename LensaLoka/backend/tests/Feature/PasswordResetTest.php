<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Auth\Notifications\ResetPassword;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Password;
use Tests\TestCase;

class PasswordResetTest extends TestCase
{
    use RefreshDatabase;

    public function test_mobile_password_reset_request_sends_a_link_without_revealing_unknown_emails(): void
    {
        Notification::fake();
        $user = User::factory()->create();

        $message = 'Jika email terdaftar, tautan untuk membuat kata sandi baru akan dikirim.';

        $this->postJson('/api/auth/forgot-password', ['email' => $user->email])
            ->assertOk()
            ->assertJsonPath('message', $message);

        Notification::assertSentTo($user, ResetPassword::class);

        $this->postJson('/api/auth/forgot-password', [
            'email' => 'unknown@example.test',
        ])->assertOk()->assertJsonPath('message', $message);
    }

    public function test_password_reset_page_updates_password_and_revokes_existing_api_tokens(): void
    {
        $user = User::factory()->create(['password' => 'old-password-123']);
        $user->createToken('existing-session');
        $token = Password::createToken($user);

        $this->get(route('password.reset', [
            'token' => $token,
            'email' => $user->email,
        ]))->assertOk()->assertSee('Buat Kata Sandi Baru');

        $this->post(route('password.update'), [
            'token' => $token,
            'email' => $user->email,
            'password' => 'new-password-123',
            'password_confirmation' => 'new-password-123',
        ])->assertRedirect(route('password.reset.complete'));

        $this->assertTrue(Hash::check('new-password-123', $user->refresh()->password));
        $this->assertDatabaseCount('personal_access_tokens', 0);
    }
}
