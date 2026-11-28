import 'package:agroconnect/utils/validaciones.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('email: formato algo@algo.algo, sin espacios', () {
    expect(emailValido('juana@ejemplo.com'), isTrue);
    expect(emailValido('  juana@ejemplo.com  '), isTrue);
    expect(emailValido('juana@ejemplo'), isFalse);
    expect(emailValido('juana ejemplo.com'), isFalse);
    expect(emailValido(''), isFalse);
  });

  test(
    'contraseña: 8 o más, con una letra (incluso con tilde) y un número',
    () {
      expect(contrasenaValida('campo2026'), isTrue);
      expect(contrasenaValida('ñandú123'), isTrue);
      expect(contrasenaValida('corta1'), isFalse);
      expect(contrasenaValida('12345678'), isFalse);
      expect(contrasenaValida('sinnumeros'), isFalse);

      final reglas = ReglasContrasena('abc');
      expect((reglas.largo, reglas.letra, reglas.numero), (false, true, false));
    },
  );

  test('fortaleza: igual que en la web', () {
    expect(fortaleza('corta'), 0);
    expect(fortaleza('campo2026'), 1); // cumple lo mínimo
    expect(fortaleza('Campo2026'), 2); // + mayúsculas y minúsculas
    expect(fortaleza('Campo2026!'), 3); // + símbolo
    expect(fortaleza('Campo2026!Naineck'), 3);
  });

  group('estado del campo', () {
    test('verde en vivo apenas es válido', () {
      expect(
        estadoCampo(valor: 'a@b.co', valido: true, tocado: false),
        EstadoCampo.ok,
      );
    });

    test('mientras escribe algo inválido, sin rojo hasta salir del campo', () {
      expect(estadoCampo(valor: 'a@', valido: false, tocado: false), isNull);
      expect(
        estadoCampo(valor: 'a@', valido: false, tocado: true),
        EstadoCampo.error,
      );
    });

    test('el error del servidor siempre manda', () {
      expect(
        estadoCampo(
          valor: 'a@b.co',
          valido: true,
          tocado: false,
          errorServidor: 'Ya está registrado.',
        ),
        EstadoCampo.error,
      );
    });
  });

  test('ValidacionFormulario: al enviar marca todo y muestra los errores', () {
    final v = ValidacionFormulario();
    const reglas = {
      'email': ReglaCampo(valor: '', valido: false, mensaje: Mensajes.email),
      'name': ReglaCampo(valor: 'Ana', valido: true, mensaje: Mensajes.nombre),
    };

    expect(v.error('email', reglas['email']!), isNull);
    expect(v.todoValido(reglas), isFalse);
    expect(v.error('email', reglas['email']!), Mensajes.email);
    expect(v.estado('name', reglas['name']!), EstadoCampo.ok);

    v.erroresDelServidor({'name': 'Nombre inválido.'});
    expect(v.error('name', reglas['name']!), 'Nombre inválido.');
    v.editar('name');
    expect(v.error('name', reglas['name']!), isNull);
  });
}
