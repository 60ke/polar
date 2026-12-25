import 'dart:io';
import 'dart:async';
import 'dart:typed_data';
import 'dart:convert';

// dart:io parses CONNECT authority as a URI scheme, which rejects numeric hosts.
// Normalize only the first request line, preserving all payload bytes.
Stream<Uint8List> normalizeAuthority(Stream<Uint8List> source) async* {
  final prefix = ascii.encode('CONNECT ');
  final buffered = BytesBuilder(copy: false);
  bool done = false;
  await for (final chunk in source) {
    if (done) {
      yield chunk;
      continue;
    }
    buffered.add(chunk);
    final bytes = buffered.toBytes();
    if (bytes.length < 8 && bytes.isNotEmpty && bytes.first == 67) continue;
    done = true;
    final match =
        bytes.length >= 8 &&
        List.generate(8, (i) => bytes[i] == prefix[i]).every((v) => v);
    if (match) {
      yield Uint8List.fromList([
        ...prefix,
        ...ascii.encode('https://'),
        ...bytes.skip(8),
      ]);
    } else {
      yield bytes;
    }
    buffered.clear();
  }
  if (buffered.isNotEmpty) yield buffered.takeBytes();
}

class AuthorityServer extends Stream<Socket> implements ServerSocket {
  final ServerSocket server;
  AuthorityServer(this.server);
  @override
  int get port => server.port;
  @override
  InternetAddress get address => server.address;
  @override
  Future<ServerSocket> close() => server.close();
  @override
  StreamSubscription<Socket> listen(
    void Function(Socket)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => server
      .map<Socket>((s) => _Client(s))
      .listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      );
}

class _Client extends Stream<Uint8List> implements Socket {
  final Socket inner;
  _Client(this.inner);
  @override
  StreamSubscription<Uint8List> listen(
    void Function(Uint8List)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => normalizeAuthority(inner).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  InternetAddress get address => inner.address;
  @override
  InternetAddress get remoteAddress => inner.remoteAddress;
  @override
  int get port => inner.port;
  @override
  int get remotePort => inner.remotePort;
  @override
  bool setOption(SocketOption option, bool value) =>
      inner.setOption(option, value);
  @override
  Uint8List getRawOption(RawSocketOption option) => inner.getRawOption(option);
  @override
  void setRawOption(RawSocketOption option) => inner.setRawOption(option);
  @override
  void destroy() => inner.destroy();
  @override
  Encoding get encoding => inner.encoding;
  @override
  set encoding(Encoding value) => inner.encoding = value;
  @override
  void add(List<int> data) => inner.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      inner.addError(error, stackTrace);
  @override
  Future addStream(Stream<List<int>> stream) => inner.addStream(stream);
  @override
  Future close() => inner.close();
  @override
  Future get done => inner.done;
  @override
  Future flush() => inner.flush();
  @override
  void write(Object? obj) => inner.write(obj);
  @override
  void writeln([Object? obj = '']) => inner.writeln(obj);
  @override
  void writeAll(Iterable objects, [String sep = '']) =>
      inner.writeAll(objects, sep);
  @override
  void writeCharCode(int charCode) => inner.writeCharCode(charCode);
}
