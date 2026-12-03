<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Validator;
use Illuminate\Support\Str;
use Illuminate\Validation\Rule;
use Illuminate\Validation\Rules\Password;

class CrearAdminCommand extends Command
{
    /**
     * The name and signature of the console command.
     *
     * @var string
     */
    protected $signature = 'agroconnect:crear-admin';

    /**
     * The console command description.
     *
     * @var string
     */
    protected $description = 'Crea un usuario administrador con correo electrónico verificado de forma interactiva.';

    /**
     * Execute the console command.
     */
    public function handle(): int
    {
        $nombre = trim((string) $this->ask('Nombre completo'));
        $email = Str::lower(trim((string) $this->ask('Correo electrónico')));
        $password = (string) $this->secret('Contraseña');
        $passwordConfirmation = (string) $this->secret('Confirmar contraseña');

        $validator = Validator::make([
            'name' => $nombre,
            'email' => $email,
            'password' => $password,
            'password_confirmation' => $passwordConfirmation,
        ], [
            'name' => ['required', 'string', 'max:255'],
            'email' => ['required', 'string', 'lowercase', 'email', 'max:255', Rule::unique(User::class, 'email')],
            'password' => ['required', 'confirmed', Password::defaults()],
        ], [
            'name.required' => 'El nombre es obligatorio.',
            'email.required' => 'El correo electrónico es obligatorio.',
            'email.email' => 'Ingresá un correo electrónico válido.',
            'email.unique' => 'Ya existe un usuario registrado con ese correo electrónico.',
            'password.required' => 'La contraseña es obligatoria.',
            'password.confirmed' => 'La confirmación de contraseña no coincide.',
        ]);

        if ($validator->fails()) {
            foreach ($validator->errors()->all() as $error) {
                $this->error($error);
            }

            return self::FAILURE;
        }

        $admin = User::create([
            'name' => $nombre,
            'email' => $email,
            'password' => Hash::make($password),
            'rol' => User::ROL_ADMIN,
            'rol_pendiente' => false,
            'inhabilitado' => false,
        ]);

        $admin->forceFill(['email_verified_at' => now()])->save();

        $this->info("Administrador '{$admin->name}' ({$admin->email}) creado correctamente.");

        return self::SUCCESS;
    }
}
