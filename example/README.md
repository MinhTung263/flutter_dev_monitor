# DevMonitor Lab — flutter_dev_monitor example

A small app to try every part of `flutter_dev_monitor` on a device or simulator.

```bash
cd example
flutter run
```

The HUD appears in the top-right corner. Long-press it to switch between the pill and the panel; tap it to open the dashboard.

| Screen | What to try |
|---|---|
| **Posts** | Real API calls (`GET /posts`, `/comments`) grouped by screen; open several posts and look at the screen map. |
| **API Lab** | GET with query params, large payloads, POST / PUT / PATCH / DELETE, multipart FormData, a 404, an unhandled UI error and an async exception. Open a request in the dashboard to inspect it or copy it as cURL. |
| **App health lab** | Fire a duplicate API call, a slow API, a 1.2 s UI freeze, and a screen that leaks ~9 MB per visit (open it 3+ times) — then check *App health* in the dashboard. |
| **Web lab** | A page inside a WebView calls APIs with `fetch` and `XMLHttpRequest`; they appear in the dashboard with the **Web** label — the screen does nothing special for it. |
| **Grid Lab** | Aligned and misaligned layouts to test the HUD's grid / ruler overlay (panel → *Grid*). |
| **Open dashboard** | `DevMonitor.openDashboard(context)` from code. |

Requests go to `jsonplaceholder.typicode.com` and `httpbin.org`, so the device needs internet access.

End-to-end check of WebView capture on a device or simulator:

```bash
flutter test integration_test/webview_api_test.dart -d <device-id>
```
