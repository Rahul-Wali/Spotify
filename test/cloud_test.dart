import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_music/features/catalog/cloud.dart';
import 'package:pulse_music/features/catalog/domain/catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Exercise the HTTP boundary without sending credentials to an external service.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  late List<Uri> requests;
  bool disconnected = false;
  setUp(() async {
    requests = [];
    disconnected = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      requests.add(request.uri);
      await request.drain<void>();
      final response = request.response;
      if (disconnected) {
        (await response.detachSocket(writeHeaders: false)).destroy();
        return;
      }
      response.headers.contentType = ContentType.json;
      if (request.uri.path == '/auth/v1/token') {
        response.statusCode = 400;
        response.write(
          jsonEncode({
            'error_code': 'invalid_credentials',
            'msg': 'Invalid login credentials',
          }),
        );
      } else if (request.uri.path == '/rest/v1/songs') {
        response.write(
          jsonEncode([
            {
              'id': 'song',
              'title': 'Solar',
              'artists': {'name': 'Test'},
              'duration': 20,
              'audio_url': 'https://example.invalid/sample.mp3',
            },
          ]),
        );
      } else {
        response.write('[]');
      }
      await response.close();
    });
    client = SupabaseClient('http://127.0.0.1:${server.port}', '');
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });
  test(
    'rejected login cannot establish a session or write private data',
    () async {
      await expectLater(
        client.auth.signInWithPassword(
          email: 'nobody@example.invalid',
          password: 'invalid',
        ),
        throwsA(isA<AuthException>()),
      );
      expect(client.auth.currentSession, isNull);
      await expectLater(
        AccountRepository(
          client,
          'other',
        ).mark('liked_songs', 'song_id', 'song', true),
        throwsStateError,
      );
      expect(requests.map((u) => u.path), ['/auth/v1/token']);
    },
  );
  test(
    'expired session without a refresh token cannot restore access',
    () async {
      // An invalid, unsigned test fixture for the SDK's local expiration check.
      final payload = base64Url.encode(utf8.encode('{"exp":1}'));
      final data = {
        'access_token': 'invalid.$payload.invalid',
        'token_type': 'bearer',
        'user': {'id': 'test'},
      };
      expect(Session.fromJson(data)!.isExpired, isTrue);
      final listener = client.auth.onAuthStateChange.listen(
        (_) {},
        onError: (Object _) {},
      );
      addTearDown(listener.cancel);
      await expectLater(
        client.auth.recoverSession(jsonEncode(data)),
        throwsA(isA<AuthException>()),
      );
      expect(client.auth.currentSession, isNull);
      expect(AccountRepository(client, 'test').guard, throwsStateError);
      expect(requests, isEmpty);
    },
  );

  test('a dropped connection is reported and catalog retry works', () async {
    final catalog = CloudCatalog(client);
    disconnected = true;
    await expectLater(catalog.fetch(Kind.song), throwsException);
    disconnected = false;
    final entries = await catalog.fetch(Kind.song);
    expect(entries.single.title, 'Solar');
  });

  test(
    'catalog sends paged filters and merges duplicate category hits',
    () async {
      final entries = await CloudCatalog(client).page('Solar', 30);
      expect(entries.single.kind, Kind.song);
      expect(entries.single.subtitle, 'Test');
      expect(
        requests.where((uri) => uri.path == '/rest/v1/songs'),
        hasLength(2),
      );
      expect(
        requests.every((uri) => uri.queryParameters['offset'] == '30'),
        isTrue,
      );
      expect(
        requests.any((uri) => uri.queryParameters['title'] == 'ilike.%Solar%'),
        true,
      );
    },
  );
}
