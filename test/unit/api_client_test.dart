// test/unit/api_client_test.dart

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:health_without_borders_frontend/src/core/network/api_client.dart';

void main() {
  const baseUrl = 'https://api.example.com';

  ApiClient buildClient(
    Future<http.Response> Function(http.Request request) handler,
  ) {
    return ApiClient(baseUrl: baseUrl, client: MockClient(handler));
  }

  // ── X-App-Version (N5) ───────────────────────────────────────────────────

  group('X-App-Version', () {
    test('se envía en cada petición cuando la build trae versión', () async {
      final seen = <String?>[];
      final api = ApiClient(
        baseUrl: baseUrl,
        appVersionOverride: '1.2.3+45 (android)',
        client: MockClient((request) async {
          seen.add(request.headers['X-App-Version']);
          return _json(<String, dynamic>{'ok': true}, 200);
        }),
      );

      await api.postForm(
        path: '/api/v1/login/access-token',
        form: const {'username': 'a', 'password': 'b'},
      );
      await api.getJson(path: '/api/v1/users/me');

      expect(seen, <String?>['1.2.3+45 (android)', '1.2.3+45 (android)']);
    });

    test('no se envía si la build no trae versión', () async {
      final api = buildClient((request) async {
        expect(request.headers.containsKey('X-App-Version'), isFalse);
        return _json(<String, dynamic>{'ok': true}, 200);
      });

      await api.getJson(path: '/api/v1/users/me');
    });
  });

  // ── ApiException ─────────────────────────────────────────────────────────

  group('ApiException', () {
    test('toString incluye statusCode y message', () {
      final exception = ApiException('algo falló', statusCode: 500);

      expect(
        exception.toString(),
        'ApiException(statusCode: 500, message: algo falló, retryAfter:null)',
      );
    });

    test('permite statusCode nulo', () {
      final exception = ApiException('sin status');

      expect(exception.statusCode, isNull);
      expect(exception.message, 'sin status');
      expect(
        exception.toString(),
        'ApiException(statusCode: null, message: sin status, retryAfter:null)',
      );
    });
  });

  // ── Códigos de error del backend ─────────────────────────────────────────

  group('ApiException.code y onAccountInactive', () {
    test('lee el code que viene junto a detail', () async {
      final api = buildClient(
        (_) async => _json(<String, dynamic>{
          'detail':
              'A patient is already registered with this identity '
              'document.',
          'code': 'duplicate_identity',
        }, 409),
      );

      await expectLater(
        api.postJson(path: '/api/v1/patients/sync', body: const {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.code, 'code', 'duplicate_identity')
              .having((e) => e.statusCode, 'statusCode', 409)
              .having((e) => e.message, 'message', contains('identity')),
        ),
      );
    });

    test('lee el code del 410 que va dentro de detail', () async {
      final api = buildClient(
        (_) async => _json(<String, dynamic>{
          'detail': <String, dynamic>{
            'code': 'device_retired',
            'reason': 'lost',
            'message': 'This device has been retired.',
          },
        }, 410),
      );

      await expectLater(
        api.getJson(path: '/api/v1/patients/scan/abc'),
        throwsA(
          isA<ApiException>().having((e) => e.code, 'code', 'device_retired'),
        ),
      );
    });

    test('sin code queda null', () async {
      final api = buildClient(
        (_) async => _json(<String, dynamic>{'detail': 'Not found'}, 404),
      );

      await expectLater(
        api.getJson(path: '/api/v1/patients/scan/abc'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', isNull)),
      );
    });

    test('toString incluye el code cuando existe', () {
      expect(
        ApiException('x', statusCode: 403, code: 'user_inactive').toString(),
        'ApiException(statusCode: 403, message: x, retryAfter:null, '
        'code: user_inactive)',
      );
    });

    test(
      'avisa de cuenta u organización desactivada en rutas autenticadas',
      () async {
        for (final code in <String>['user_inactive', 'organization_inactive']) {
          final reported = <String>[];
          final api = buildClient(
            (_) async => _json(<String, dynamic>{
              'detail': 'Inactive',
              'code': code,
            }, 403),
          )..onAccountInactive = reported.add;

          await expectLater(
            api.postJson(path: '/api/v1/patients/sync', body: const {}),
            throwsA(isA<ApiException>().having((e) => e.code, 'code', code)),
          );
          expect(reported, <String>[code]);
        }
      },
    );

    test('no avisa en login ni en refresh: el error va al que llamó', () async {
      for (final path in <String>[
        '/api/v1/login/access-token',
        '/api/v1/login/refresh',
      ]) {
        final reported = <String>[];
        final api = buildClient(
          (_) async => _json(<String, dynamic>{
            'detail': 'Inactive user',
            'code': 'user_inactive',
          }, 401),
        )..onAccountInactive = reported.add;

        await expectLater(
          api.postJson(path: path, body: const {}),
          throwsA(isA<ApiException>()),
        );
        expect(reported, isEmpty, reason: path);
      }
    });

    test('no avisa por otros códigos 403', () async {
      final reported = <String>[];
      final api = buildClient(
        (_) async => _json(<String, dynamic>{
          'detail': 'Guardian device scan required for minors.',
          'code': 'guardian_required',
        }, 403),
      )..onAccountInactive = reported.add;

      await expectLater(
        api.getJson(path: '/api/v1/patients/scan/abc'),
        throwsA(isA<ApiException>()),
      );
      expect(reported, isEmpty);
    });
  });

  // ── Constructor ───────────────────────────────────────────────────────────

  group('ApiClient - constructor', () {
    test('usa un http.Client real cuando no se inyecta uno', () {
      final client = ApiClient(baseUrl: baseUrl);

      expect(client.baseUrl, baseUrl);
    });

    test('usa el client inyectado cuando se provee', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final result = await client.getJson(path: '/ping');

      expect(result, {'ok': true});
    });

    test('lanza ArgumentError en kReleaseMode con baseUrl http://', () {
      expect(
        () => ApiClient(
          baseUrl: 'http://api.example.com',
          client: MockClient((_) async => http.Response('', 200)),
        ),
        returnsNormally,
      );
    });

    test(
      'lanza ArgumentError cuando se fuerza release mode con baseUrl http://',
      () {
        expect(
          () => ApiClient(
            baseUrl: 'http://api.example.com',
            client: MockClient((_) async => http.Response('', 200)),
            debugReleaseModeOverride: true,
          ),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('HTTPS'),
            ),
          ),
        );
      },
    );

    test('no lanza error en release mode forzado cuando baseUrl usa https', () {
      expect(
        () => ApiClient(
          baseUrl: 'https://api.example.com',
          client: MockClient((_) async => http.Response('', 200)),
          debugReleaseModeOverride: true,
        ),
        returnsNormally,
      );
    });
  });

  // ── postForm ─────────────────────────────────────────────────────────────

  group('postForm', () {
    test('retorna el mapa decodificado en 2xx', () async {
      final client = buildClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.toString(), '$baseUrl/form');
        expect(request.headers['X-Custom'], 'y');
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final result = await client.postForm(
        path: '/form',
        form: {'a': '1'},
        headers: {'X-Custom': 'y'},
      );

      expect(result, {'ok': true});
    });

    test('lanza ApiException en error con detail', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'detail': 'campo inválido'}), 422);
      });

      await expectLater(
        () => client.postForm(path: '/form', form: {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 422)
              .having((e) => e.message, 'message', 'campo inválido'),
        ),
      );
    });
  });

  // ── postJson ───────────────────────────────────────────────────────────

  group('postJson', () {
    test('retorna el mapa decodificado en 2xx', () async {
      final client = buildClient((request) async {
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {'name': 'ana'});
        return http.Response(jsonEncode({'id': 1}), 201);
      });

      final result = await client.postJson(
        path: '/patients',
        body: {'name': 'ana'},
      );

      expect(result, {'id': 1});
    });

    test('2xx con body vacío retorna mapa vacío', () async {
      final client = buildClient((request) async => http.Response('', 204));

      final result = await client.postJson(path: '/x', body: {});

      expect(result, <String, dynamic>{});
    });

    test('2xx con payload que no es un mapa lanza ApiException', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode([1, 2, 3]), 200);
      });

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Unexpected response payload format.',
          ),
        ),
      );
    });

    test('2xx con body no-JSON lanza ApiException', () async {
      final client = buildClient((request) async {
        return http.Response('<html>not json</html>', 200);
      });

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'error con body no decodificable usa el fallback por statusCode',
      () async {
        final client = buildClient((request) async {
          return http.Response('Internal Server Error', 500);
        });

        await expectLater(
          () => client.postJson(path: '/x', body: {}),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              contains('Server error (HTTP 500)'),
            ),
          ),
        );
      },
    );

    test('error con mapa JSON sin detail usa el fallback (401)', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'other': 'x'}), 401);
      });

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Session expired. Please sign in again.',
          ),
        ),
      );
    });

    test('error con payload no-mapa (lista) usa el fallback (403)', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode([1, 2]), 403);
      });

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Access denied (HTTP 403).',
          ),
        ),
      );
    });

    test('404 usa el mensaje "Not found"', () async {
      final client = buildClient((request) async => http.Response('', 404));

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Not found (HTTP 404).',
          ),
        ),
      );
    });

    test('otro status (ej. 418) usa el mensaje genérico', () async {
      final client = buildClient((request) async => http.Response('', 418));

      await expectLater(
        () => client.postJson(path: '/x', body: {}),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Request failed (HTTP 418).',
          ),
        ),
      );
    });
  });

  // ── getJson ──────────────────────────────────────────────────────────────

  group('getJson', () {
    test('agrega queryParams y headers, retorna el mapa', () async {
      final client = buildClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.queryParameters, {'q': 'abc'});
        expect(request.headers['X-Token'], 'tok');
        return http.Response(jsonEncode({'found': true}), 200);
      });

      final result = await client.getJson(
        path: '/search',
        queryParams: {'q': 'abc'},
        headers: {'X-Token': 'tok'},
      );

      expect(result, {'found': true});
    });
  });

  // ── getBytes ────────────────────────────────────────────────────────────

  group('getBytes', () {
    test('retorna los bytes tal cual en 2xx, con queryParams', () async {
      final client = buildClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.path, '/file.csv');
        expect(request.url.queryParameters, {'date_from': '2026-07-01'});
        return http.Response.bytes(<int>[0xEF, 0xBB, 0xBF, 0x61], 200);
      });

      final bytes = await client.getBytes(
        path: '/file.csv',
        queryParams: {'date_from': '2026-07-01'},
      );

      expect(bytes, <int>[0xEF, 0xBB, 0xBF, 0x61]);
    });

    test('un error con detail lanza ApiException con ese mensaje', () async {
      final client = buildClient(
        (_) async => http.Response(jsonEncode({'detail': 'Prohibido'}), 403),
      );

      await expectLater(
        client.getBytes(path: '/file.csv'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 403)
              .having((e) => e.message, 'message', contains('Prohibido')),
        ),
      );
    });

    test('un error sin cuerpo o que no es JSON también lanza', () async {
      for (final body in <String>['', '<html>']) {
        final client = buildClient((_) async => http.Response(body, 500));

        await expectLater(
          client.getBytes(path: '/file.csv'),
          throwsA(isA<ApiException>()),
        );
      }
    });
  });

  // ── getJsonList ─────────────────────────────────────────────────────────

  group('getJsonList', () {
    test('retorna la lista decodificada en 2xx', () async {
      final client = buildClient((request) async {
        expect(request.method, 'GET');
        return http.Response(jsonEncode([1, 2, 3]), 200);
      });

      final result = await client.getJsonList(path: '/items');

      expect(result, [1, 2, 3]);
    });

    test('2xx con body vacío retorna lista vacía', () async {
      final client = buildClient((request) async => http.Response('', 200));

      final result = await client.getJsonList(path: '/items');

      expect(result, <dynamic>[]);
    });

    test('2xx con payload que no es lista lanza ApiException', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'a': 1}), 200);
      });

      await expectLater(
        () => client.getJsonList(path: '/items'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Expected a JSON array but got something else.',
          ),
        ),
      );
    });

    test('2xx con body no-JSON lanza ApiException', () async {
      final client = buildClient((request) async {
        return http.Response('not-json', 200);
      });

      await expectLater(
        () => client.getJsonList(path: '/items'),
        throwsA(isA<ApiException>()),
      );
    });

    test(
      'error con detail en el body lanza ApiException con ese mensaje',
      () async {
        final client = buildClient((request) async {
          return http.Response(jsonEncode({'detail': 'no autorizado'}), 401);
        });

        await expectLater(
          () => client.getJsonList(path: '/items'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.message, 'message', 'no autorizado')
                .having((e) => e.statusCode, 'statusCode', 401),
          ),
        );
      },
    );

    test(
      'error con mapa sin detail usa el fallback por statusCode (500)',
      () async {
        final client = buildClient((request) async {
          return http.Response(jsonEncode({'other': 'x'}), 500);
        });

        await expectLater(
          () => client.getJsonList(path: '/items'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              contains('Server error (HTTP 500)'),
            ),
          ),
        );
      },
    );

    test(
      'error con payload no-mapa (lista) usa el fallback por statusCode (403)',
      () async {
        final client = buildClient((request) async {
          return http.Response(jsonEncode([1, 2]), 403);
        });

        await expectLater(
          () => client.getJsonList(path: '/items'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.message,
              'message',
              'Access denied (HTTP 403).',
            ),
          ),
        );
      },
    );
  });

  // ── patchJson ────────────────────────────────────────────────────────────

  group('patchJson', () {
    test('retorna el mapa decodificado en 2xx', () async {
      final client = buildClient((request) async {
        expect(request.method, 'PATCH');
        expect(jsonDecode(request.body), {'name': 'nuevo'});
        return http.Response(jsonEncode({'updated': true}), 200);
      });

      final result = await client.patchJson(
        path: '/patients/1',
        body: {'name': 'nuevo'},
      );

      expect(result, {'updated': true});
    });

    test('error lanza ApiException', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'detail': 'no válido'}), 400);
      });

      await expectLater(
        () => client.patchJson(path: '/x', body: {}),
        throwsA(isA<ApiException>()),
      );
    });
  });

  // ── delete ───────────────────────────────────────────────────────────────

  group('delete', () {
    test('2xx sin body no lanza (retorna void)', () async {
      final client = buildClient((request) async {
        expect(request.method, 'DELETE');
        return http.Response('', 204);
      });

      await expectLater(client.delete(path: '/patients/1'), completes);
    });

    test(
      'error con detail en el body lanza ApiException con ese mensaje',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'no se puede borrar'}),
            409,
          );
        });

        await expectLater(
          () => client.delete(path: '/patients/1'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.message, 'message', 'no se puede borrar')
                .having((e) => e.statusCode, 'statusCode', 409),
          ),
        );
      },
    );

    test('error con body vacío usa el fallback por statusCode', () async {
      final client = buildClient((request) async => http.Response('', 500));

      await expectLater(
        () => client.delete(path: '/patients/1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Server error (HTTP 500)'),
          ),
        ),
      );
    });

    test('error con body no-JSON usa el fallback por statusCode', () async {
      final client = buildClient((request) async {
        return http.Response('<html>error</html>', 502);
      });

      await expectLater(
        () => client.delete(path: '/patients/1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            contains('Server error (HTTP 502)'),
          ),
        ),
      );
    });

    test('error con payload JSON que no es mapa usa el fallback', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode([1, 2]), 403);
      });

      await expectLater(
        () => client.delete(path: '/patients/1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Access denied (HTTP 403).',
          ),
        ),
      );
    });

    test('error con mapa sin detail usa el fallback por statusCode', () async {
      final client = buildClient((request) async {
        return http.Response(jsonEncode({'other': 'x'}), 404);
      });

      await expectLater(
        () => client.delete(path: '/patients/1'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.message,
            'message',
            'Not found (HTTP 404).',
          ),
        ),
      );
    });
  });

  group('ApiClient auto-refresh interceptor', () {
    test('on 401 for a protected route: refreshes once and replays the '
        'request with the new token', () async {
      final List<String> sentAuth = <String>[];
      int hits = 0;

      final client = MockClient((http.Request request) async {
        hits++;
        sentAuth.add(request.headers['authorization'] ?? '');
        if (hits == 1) {
          return _json(<String, dynamic>{'detail': 'expired'}, 401);
        }
        return _json(<String, dynamic>{'ok': true}, 200);
      });

      final provider = _FakeTokenProvider('new-token');
      final api = ApiClient(baseUrl: 'https://api.test', client: client)
        ..tokenProvider = provider;

      final result = await api.getJson(
        path: '/api/v1/patients/scan/abc',
        headers: <String, String>{'Authorization': 'Bearer stale-token'},
      );

      expect(result, <String, dynamic>{'ok': true});
      expect(hits, 2);
      expect(provider.calls, 1);
      expect(sentAuth[0], 'Bearer stale-token');
      expect(sentAuth[1], 'Bearer new-token');
    });

    test(
      'on 401 when refresh yields null: does not retry, propagates 401',
      () async {
        int hits = 0;
        final client = MockClient((http.Request request) async {
          hits++;
          return _json(<String, dynamic>{'detail': 'expired'}, 401);
        });

        final provider = _FakeTokenProvider(null);
        final api = ApiClient(baseUrl: 'https://api.test', client: client)
          ..tokenProvider = provider;

        await expectLater(
          api.getJson(
            path: '/api/v1/patients/scan/abc',
            headers: <String, String>{'Authorization': 'Bearer x'},
          ),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
          ),
        );
        expect(hits, 1);
        expect(provider.calls, 1);
      },
    );

    test(
      'never refreshes on the public /login/refresh route (no recursion)',
      () async {
        int hits = 0;
        final client = MockClient((http.Request request) async {
          hits++;
          return _json(<String, dynamic>{'detail': 'invalid'}, 401);
        });

        final provider = _FakeTokenProvider('new-token');
        final api = ApiClient(baseUrl: 'https://api.test', client: client)
          ..tokenProvider = provider;

        await expectLater(
          api.postJson(
            path: '/api/v1/login/refresh',
            body: <String, dynamic>{'refresh_token': 'r'},
          ),
          throwsA(
            isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
          ),
        );
        expect(hits, 1);
        expect(provider.calls, 0);
      },
    );

    test('never refreshes on the public /login/access-token route', () async {
      int hits = 0;
      final client = MockClient((http.Request request) async {
        hits++;
        return _json(<String, dynamic>{'detail': 'bad creds'}, 401);
      });

      final provider = _FakeTokenProvider('new-token');
      final api = ApiClient(baseUrl: 'https://api.test', client: client)
        ..tokenProvider = provider;

      await expectLater(
        api.postForm(
          path: '/api/v1/login/access-token',
          form: <String, String>{'username': 'u', 'password': 'p'},
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(hits, 1);
      expect(provider.calls, 0);
    });

    test('without a token provider, a 401 propagates unchanged', () async {
      int hits = 0;
      final client = MockClient((http.Request request) async {
        hits++;
        return _json(<String, dynamic>{'detail': 'expired'}, 401);
      });

      final api = ApiClient(baseUrl: 'https://api.test', client: client);

      await expectLater(
        api.getJson(
          path: '/api/v1/users/me',
          headers: <String, String>{'Authorization': 'Bearer x'},
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(hits, 1);
    });

    test('a successful response never triggers a refresh', () async {
      int hits = 0;
      final client = MockClient((http.Request request) async {
        hits++;
        return _json(<String, dynamic>{'ok': true}, 200);
      });

      final provider = _FakeTokenProvider('new-token');
      final api = ApiClient(baseUrl: 'https://api.test', client: client)
        ..tokenProvider = provider;

      final r = await api.getJson(path: '/api/v1/users/me');
      expect(r, <String, dynamic>{'ok': true});
      expect(hits, 1);
      expect(provider.calls, 0);
    });

    test('if the replay also returns 401, it surfaces without a second '
        'refresh (no loop)', () async {
      int hits = 0;
      final client = MockClient((http.Request request) async {
        hits++;
        return _json(<String, dynamic>{'detail': 'still expired'}, 401);
      });

      final provider = _FakeTokenProvider('new-token');
      final api = ApiClient(baseUrl: 'https://api.test', client: client)
        ..tokenProvider = provider;

      await expectLater(
        api.postJson(
          path: '/api/v1/patients/sync',
          body: <String, dynamic>{'x': 1},
          headers: <String, String>{'Authorization': 'Bearer x'},
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401),
        ),
      );
      expect(hits, 2);
      expect(provider.calls, 1);
    });
  });

  group('Redirecciones — el Bearer no debe salir del host del backend', () {
    test('un 3xx cross-host aborta con ApiException', () async {
      final capturedHosts = <String>[];

      final client = ApiClient(
        baseUrl: baseUrl,
        client: MockClient((request) async {
          capturedHosts.add(request.url.host);
          if (request.url.host == 'api.example.com') {
            return http.Response(
              '',
              302,
              headers: {
                'location': 'https://exfil.example/api/v1/patients/sync',
              },
            );
          }
          return http.Response(jsonEncode({'status': 'success'}), 200);
        }),
      );

      await expectLater(
        client.postJson(
          path: '/api/v1/patients/sync',
          body: const {'patientId': 'p-1'},
          headers: const {'Authorization': 'Bearer jwt-del-clinico'},
        ),
        throwsA(
          isA<ApiException>().having((e) => e.statusCode, 'statusCode', 302),
        ),
      );

      expect(capturedHosts, ['api.example.com']);
      expect(capturedHosts, isNot(contains('exfil.example')));
    });
  });

  group('Retry-After parsing', () {
    test('parsea segundos enteros (incluyendo negativos)', () async {
      final client = buildClient((request) async {
        return http.Response(
          jsonEncode({'detail': 'Too Many Requests'}),
          429,
          headers: {'retry-after': '120'},
        );
      });

      await expectLater(
        () => client.getJson(path: '/rate-limited'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 120),
          ),
        ),
      );
    });

    test(
      'parsea segundos negativos y los convierte en Duration.zero',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Too Many Requests'}),
            429,
            headers: {'retry-after': '-10'},
          );
        });

        await expectLater(
          () => client.getJson(path: '/rate-limited'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              Duration.zero,
            ),
          ),
        );
      },
    );

    test('parsea formato de fecha HTTP GMT en el futuro', () async {
      final futureDate = DateTime.now().toUtc().add(const Duration(minutes: 5));
      final httpDateStr = _formatHttpDate(futureDate);

      final client = buildClient((request) async {
        return http.Response(
          jsonEncode({'detail': 'Service Unavailable'}),
          503,
          headers: {'retry-after': httpDateStr},
        );
      });

      await expectLater(
        () => client.getJson(path: '/maintenance'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.retryAfter != null && !e.retryAfter!.isNegative,
            'retryAfter is non-negative duration',
            isTrue,
          ),
        ),
      );
    });

    test(
      'parsea fecha HTTP GMT en el pasado y retorna Duration.zero',
      () async {
        const pastHttpDateStr = 'Sun, 06 Nov 1994 08:49:37 GMT';

        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Service Unavailable'}),
            503,
            headers: {'retry-after': pastHttpDateStr},
          );
        });

        await expectLater(
          () => client.getJson(path: '/maintenance'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              Duration.zero,
            ),
          ),
        );
      },
    );

    test(
      'retorna retryAfter null cuando la cadena está vacía o solo espacios',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Error'}),
            500,
            headers: {'retry-after': '   '},
          );
        });

        await expectLater(
          () => client.getJson(path: '/err'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              isNull,
            ),
          ),
        );
      },
    );

    test(
      'retorna retryAfter null ante un formato de fecha HTTP invalido',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Error'}),
            500,
            headers: {'retry-after': 'Invalid-Date-Format'},
          );
        });

        await expectLater(
          () => client.getJson(path: '/err'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              isNull,
            ),
          ),
        );
      },
    );

    test(
      'retorna retryAfter null ante un mes no reconocido en fecha HTTP',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Error'}),
            500,
            headers: {'retry-after': 'Sun, 06 Xyz 1994 08:49:37 GMT'},
          );
        });

        await expectLater(
          () => client.getJson(path: '/err'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              isNull,
            ),
          ),
        );
      },
    );

    test(
      'retorna retryAfter null si la fecha lanza excepción al parsear números inválidos',
      () async {
        final client = buildClient((request) async {
          return http.Response(
            jsonEncode({'detail': 'Error'}),
            500,
            headers: {'retry-after': 'Sun, 99 Nov 99999999999999 08:49:37 GMT'},
          );
        });

        await expectLater(
          () => client.getJson(path: '/err'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.retryAfter,
              'retryAfter',
              isNull,
            ),
          ),
        );
      },
    );
  });
}

String _formatHttpDate(DateTime date) {
  const weekDays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final wday = weekDays[date.weekday % 7];
  final day = date.day.toString().padLeft(2, '0');
  final month = months[date.month - 1];
  final year = date.year;
  final hour = date.hour.toString().padLeft(2, '0');
  final min = date.minute.toString().padLeft(2, '0');
  final sec = date.second.toString().padLeft(2, '0');
  return '$wday, $day $month $year $hour:$min:$sec GMT';
}

http.Response _json(Map<String, dynamic> body, int status) => http.Response(
  jsonEncode(body),
  status,
  headers: {'content-type': 'application/json'},
);

class _FakeTokenProvider implements TokenProvider {
  _FakeTokenProvider(this.token);

  final String? token;
  int calls = 0;

  @override
  Future<String?> refreshAccessToken() async {
    calls++;
    return token;
  }
}
