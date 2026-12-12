<#--
  Every page Keycloak would draw for this realm ends here instead: CodeMentor never shows
  Keycloak's own UI (user decision 2026-12-12). Learners only reach a Keycloak page when a
  Google/Facebook sign-in fails, is cancelled, or the flow expires; the app draws the answer.

  - Inside the sign-in popup: tell the app (`codementor:auth-error`, plus the older
    `codementor:account-suspended` for a suspended account) and close the popup. The app only
    accepts these messages from the Keycloak origin; they carry the message text, nothing else.
  - Without a popup: send the browser to the client's /login with the message.
  - Neither possible: a plain CodeMentor line, no Keycloak chrome.

  error.ftl and login.ftl import this macro too, so every entry point behaves the same.
-->
<#macro registrationLayout bodyClass="" displayInfo=false displayMessage=true displayRequiredFields=false showAnotherWayIfPresent=true>
<#assign summary = (message?? && message.summary??)?then(message.summary, "")>
<#assign suspended = summary?has_content && summary == msg("accountDisabledMessage")>
<#assign home = (client?? && client.baseUrl?has_content)?then(client.baseUrl, "")>
<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <meta name="robots" content="noindex" />
  <title>CodeMentor</title>
  <style>
    body { margin: 0; min-height: 100vh; display: grid; place-items: center; background: #fff; color: #18181b;
           font: 14px/1.5 Inter, ui-sans-serif, system-ui, -apple-system, "Segoe UI", sans-serif; }
    p { max-width: 32rem; padding: 0 1.5rem; text-align: center; }
    a { color: #c2410c; font-weight: 600; }
  </style>
</head>
<body>
  <p id="cm-status">Đang quay lại CodeMentor…</p>
  <script>
    (function () {
      var message = "${summary?js_string?no_esc}";
      var suspended = ${suspended?c};
      var home = "${home?js_string?no_esc}".replace(/\/+$/, "");
      if (window.opener && !window.opener.closed) {
        window.opener.postMessage({ type: suspended ? "codementor:account-suspended" : "codementor:auth-error", message: message }, "*");
        window.close();
        return;
      }
      if (home) {
        location.replace(home + "/login?" + (suspended ? "reason=suspended" : "authError=" + encodeURIComponent(message || "Không đăng nhập được. Vui lòng thử lại.")));
        return;
      }
      document.getElementById("cm-status").textContent = (message || "Không đăng nhập được.") + " Hãy đóng trang này và thử lại trên CodeMentor.";
    })();
  </script>
</body>
</html>
</#macro>
