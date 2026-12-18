import 'dart:io';

/// 只接受独立的主机名或 IP 和端口，不接受 URL、凭据或多个代理指令。
Uri? parseHttpProxy(String host, String port) {
  host = host.trim();
  final number = int.tryParse(port.trim(), radix: 10);
  if (number == null || number < 1 || number > 65535) return null;
  if (host.startsWith('[') && host.endsWith(']')) {
    host = host.substring(1, host.length - 1);
    if (!host.contains(':')) return null;
  }
  if (host.contains(':')) {
    if (InternetAddress.tryParse(host)?.type != InternetAddressType.IPv6) {
      return null;
    }
  } else if (!RegExp(r'^[a-zA-Z0-9_-]+(?:\.[a-zA-Z0-9_-]+)*\.?$')
      .hasMatch(host)) {
    return null;
  }
  return Uri(scheme: 'http', host: host, port: number);
}

/// HttpClient 默认读取环境代理。显式清空查找函数才会直接连接。
void configureHttpProxy(HttpClient client, Uri? proxy) {
  client.findProxy = proxy == null
      ? null
      : (_) => 'PROXY ${proxy.host}:${proxy.port}';
}
