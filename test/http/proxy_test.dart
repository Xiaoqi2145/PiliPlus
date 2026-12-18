import 'dart:convert';
import 'dart:io';

import 'package:PiliPlus/http/proxy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses custom host, IPv6 and port without dropping port 80', () {
    final proxy = parseHttpProxy(' example.org ', ' 80 ')!;
    expect(proxy.host, 'example.org');
    expect(proxy.port, 80);
    expect(parseHttpProxy('[::1]', '8080')?.host, '::1');
    expect(parseHttpProxy('127.0.0.1', '65535')?.port, 65535);
  });

  test('rejects malformed proxy settings', () {
    for (final host in [
      '',
      'http://localhost',
      'a:123',
      'a;b',
      'user@host',
      'a b',
    ]) {
      expect(parseHttpProxy(host, '8888'), isNull);
    }
    for (final port in ['', '0', '-1', '65536', '0x50', 'abc']) {
      expect(parseHttpProxy('localhost', port), isNull);
    }
  });

  test('direct mode ignores inherited proxy and manual mode uses only configured proxy', () async {
    Future<HttpServer> serve(String label) async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((request) async {
        request.response.write(label);
        await request.response.close();
      });
      return server;
    }

    final origin = await serve('direct');
    final inherited = await serve('inherited');
    final manual = await serve('manual');
    final url = Uri.parse('http://127.0.0.1:${origin.port}/test');
    Future<String> fetch({bool baseline = false, Uri? proxy}) async {
      final client = HttpClient()
        ..findProxy = (_) => 'PROXY 127.0.0.1:${inherited.port}';
      try {
        if (!baseline) configureHttpProxy(client, proxy);
        final request = await client.getUrl(url);
        final response = await request.close();
        return await utf8.decoder.bind(response).join();
      } finally {
        client.close(force: true);
      }
    }

    expect(await fetch(baseline: true), 'inherited');
    expect(await fetch(), 'direct');
    final proxy = parseHttpProxy('127.0.0.1', manual.port.toString());
    expect(await fetch(proxy: proxy), 'manual');
    expect(await fetch(), 'direct');
  });
}
