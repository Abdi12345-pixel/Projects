<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Tests\TestCase;

class AccountProfileTest extends TestCase
{
    use RefreshDatabase;

    public function test_client_can_update_profile_name(): void
    {
        $client = User::factory()->create(['role' => 'client']);

        $this->actingAs($client)
            ->putJson('/api/profile', ['name' => 'Nadia Putri'])
            ->assertOk()
            ->assertJsonPath('user.name', 'Nadia Putri')
            ->assertJsonPath('user.role', 'client');

        $this->assertSame('Nadia Putri', $client->refresh()->name);
    }

    public function test_client_can_upload_a_profile_photo(): void
    {
        Storage::fake('public');
        $client = User::factory()->create(['role' => 'client']);

        $response = $this->actingAs($client)->post('/api/profile/photo', [
            'photo' => UploadedFile::fake()->image('profile.png'),
        ], ['Accept' => 'application/json']);

        $response->assertOk()
            ->assertJsonPath('user.role', 'client');

        $this->assertStringContainsString(
            '/storage/profile-photos/',
            $response->json('user.profile_photo_url'),
        );
        Storage::disk('public')->assertExists($client->refresh()->profile_photo_path);
    }
}
