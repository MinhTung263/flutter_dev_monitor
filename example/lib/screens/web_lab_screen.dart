import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// A web page inside a WebView that calls APIs with fetch and XHR.
/// DevMonitor lists them under the "Web" label — the app does not need to
/// change anything.
class WebLabScreen extends StatefulWidget {
  const WebLabScreen({super.key});

  @override
  State<WebLabScreen> createState() => _WebLabScreenState();
}

class _WebLabScreenState extends State<WebLabScreen> {
  late final WebViewController _controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..loadHtmlString(_html, baseUrl: 'https://jsonplaceholder.typicode.com/');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Web lab')),
      body: WebViewWidget(controller: _controller),
    );
  }
}

const _html = '''
<!doctype html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
  body { font: 16px -apple-system, Roboto, sans-serif; margin: 20px; color: #1c1c1e; }
  button { font: inherit; padding: 12px 16px; border-radius: 12px; border: 0;
           background: #007aff; color: #fff; margin: 4px 0; width: 100%; }
  pre { background: #f2f2f7; padding: 12px; border-radius: 12px; white-space: pre-wrap; }
</style>
</head>
<body>
  <h1 id="h">Web page</h1>
  <p>This page calls APIs by itself. Open the DevMonitor dashboard: they show up with the <b>Web</b> label.</p>
  <button onclick="getPost()">fetch GET /posts/1</button>
  <button onclick="createPost()">fetch POST /posts</button>
  <button onclick="xhrUser()">XHR GET /users/1</button>
  <button onclick="notFound()">XHR GET /missing (404)</button>
  <pre id="out">Loading…</pre>
<script>
  window.__labErr = [];
  window.addEventListener('error', function (e) { __labErr.push(String(e.message)); });
  window.addEventListener('unhandledrejection', function (e) { __labErr.push('rej ' + String(e.reason)); });
  var out = document.getElementById('out');
  function show(t) { out.textContent = t; }
  function getPost() {
    return fetch('/posts/1').then(r => r.json()).then(j => show('GET /posts/1 → ' + j.title));
  }
  function createPost() {
    return fetch('/posts', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body: JSON.stringify({ title: 'DevMonitor', body: 'from a WebView', userId: 1 })
    }).then(r => r.json()).then(j => show('POST /posts → id ' + j.id));
  }
  function xhr(path, done) {
    var x = new XMLHttpRequest();
    x.open('GET', path);
    x.onloadend = function () { done(x); };
    x.send();
  }
  function xhrUser() { xhr('/users/1', x => show('XHR /users/1 → ' + x.status)); }
  function notFound() { xhr('/missing-endpoint', x => show('XHR /missing-endpoint → ' + x.status)); }
  // On load: one call right away (usually before DevMonitor hooks the page),
  // then more after a moment.
  try { getPost(); } catch (e) { __labErr.push('sync ' + e); }
  setTimeout(xhrUser, 1500);
  setTimeout(createPost, 2500);
  // Single-page navigation without a <title>: DevMonitor names each web
  // screen from its <h1>, or from its path when there is none.
  setTimeout(function () {
    history.pushState({}, '', '/steps/42?token=abc');
    document.getElementById('h').textContent = 'Step 2';
    fetch('/comments/1').then(r => r.json()).then(j => show('GET /comments/1 → ' + j.email));
  }, 3500);
  setTimeout(function () {
    history.pushState({}, '', '/summary');
    document.getElementById('h').remove();
    xhr('/todos/1', x => show('XHR /todos/1 → ' + x.status));
  }, 5000);
  // Fire-and-forget beacon (analytics libraries use it).
  setTimeout(function () {
    navigator.sendBeacon('/comments', JSON.stringify({ event: 'lab' }));
  }, 5500);
  // An iframe that calls an API by itself.
  setTimeout(function () {
    var f = document.createElement('iframe');
    f.style.cssText = 'width:100%;height:60px;border:0';
    f.srcdoc = '<script>fetch("https://jsonplaceholder.typicode.com/albums/1")' +
      '.then(r => r.json()).then(j => document.write("iframe: " + j.title));<\\/script>';
    document.body.appendChild(f);
  }, 6000);
  // A request right before the page navigates away: it must not be lost.
  setTimeout(function () {
    fetch('/users/2').then(r => r.json()).then(function () {
      location.assign('https://jsonplaceholder.typicode.com/todos/2');
    });
  }, 7000);
</script>
</body>
</html>
''';
