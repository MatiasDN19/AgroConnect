<!DOCTYPE html>
<html lang="es">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Código de verificación - AgroConnect</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            background-color: #f8fafc;
            color: #1e293b;
            margin: 0;
            padding: 24px;
        }
        .container {
            max-width: 600px;
            margin: 0 auto;
            background: #ffffff;
            border-radius: 8px;
            padding: 32px;
            box-shadow: 0 1px 3px rgba(0, 0, 0, 0.1);
        }
        .header {
            border-bottom: 2px solid #0284c7;
            padding-bottom: 16px;
            margin-bottom: 24px;
        }
        .header h1 {
            color: #0369a1;
            font-size: 24px;
            margin: 0;
        }
        .content {
            font-size: 16px;
            line-height: 1.6;
        }
        .codigo-box {
            background-color: #f1f5f9;
            border: 2px dashed #0284c7;
            border-radius: 8px;
            text-align: center;
            padding: 16px;
            margin: 24px 0;
        }
        .codigo {
            font-size: 32px;
            font-weight: bold;
            letter-spacing: 8px;
            color: #0f172a;
        }
        .aviso {
            font-size: 14px;
            color: #64748b;
        }
        .footer {
            margin-top: 32px;
            border-top: 1px solid #e2e8f0;
            padding-top: 16px;
            font-size: 12px;
            color: #64748b;
            text-align: center;
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header">
            <h1>AgroConnect</h1>
        </div>
        <div class="content">
            <p>Hola,</p>
            <p>Ingresaste con tu cuenta de administrador. Para completar el acceso al panel, utilizá el siguiente código de verificación:</p>

            <div class="codigo-box">
                <span class="codigo">{{ $codigo }}</span>
            </div>

            <p class="aviso">Este código vencerá en <strong>10 minutos</strong>. Si no intentaste iniciar sesión, por favor cambiá tu contraseña inmediatamente.</p>
        </div>
        <div class="footer">
            <p>Este es un correo automático enviado por AgroConnect - Consorcio Productivo de Laguna Naineck.</p>
        </div>
    </div>
</body>
</html>
