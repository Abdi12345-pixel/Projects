<?php

use App\Http\Controllers\Admin\AdminAuthController;
use App\Http\Controllers\Admin\AdminManagementController;
use App\Http\Controllers\Admin\AdminPaymentController;
use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
});

Route::get('/admin/login', [AdminAuthController::class, 'create'])->name('admin.login');
Route::post('/admin/login', [AdminAuthController::class, 'store'])->name('admin.login.store');
Route::middleware(['auth', 'role:admin'])->prefix('admin')->name('admin.')->group(function () {
    Route::get('/', fn () => redirect()->route('admin.payments.index'))->name('home');
    Route::get('/payments', [AdminPaymentController::class, 'index'])->name('payments.index');
    Route::get('/users', [AdminManagementController::class, 'users'])->name('users.index');
    Route::post('/vendors/{user}/verify', [AdminManagementController::class, 'verifyVendor'])
        ->name('vendors.verify');
    Route::delete('/portfolio/{portfolioItem}', [AdminManagementController::class, 'deletePortfolioItem'])
        ->name('portfolio.delete');
    Route::get('/reports', [AdminManagementController::class, 'reports'])->name('reports.index');
    Route::post('/reports/{userReport}/resolve', [AdminManagementController::class, 'resolveReport'])
        ->name('reports.resolve');
    Route::get('/payments/{paymentEvidence}/proof', [AdminPaymentController::class, 'proof'])
        ->name('payments.proof');
    Route::post('/payments/{paymentEvidence}/approve', [AdminPaymentController::class, 'approve'])
        ->name('payments.approve');
    Route::post('/payments/{paymentEvidence}/reject', [AdminPaymentController::class, 'reject'])
        ->name('payments.reject');
    Route::post('/logout', [AdminAuthController::class, 'destroy'])->name('logout');
});
