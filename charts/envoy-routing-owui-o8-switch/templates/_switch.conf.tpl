{{- /* nginx config of the switch service. Server-side Set-Cookie; HttpOnly, so page scripts can't change it. */ -}}
{{- define "switch.conf" -}}
{{- $c := .Values.cookie -}}
{{- $d := $c.domain | default "" -}}
{{- $p := .Values.paths.switch -}}
{{- if not (regexMatch "^[A-Za-z0-9_]+$" $c.name) }}{{ fail "cookie.name: letters, digits and _ only (nginx variable)" }}{{ end -}}
{{- if not (regexMatch "^[A-Za-z0-9_.-]+$" $c.value) }}{{ fail "cookie.value: letters, digits and _ . - only" }}{{ end -}}
{{- if not (regexMatch "^[A-Za-z0-9.-]*$" $d) }}{{ fail "cookie.domain: a domain name" }}{{ end -}}
{{- if not (regexMatch "^/[A-Za-z0-9_/-]*[A-Za-z0-9_-]$" $p) }}{{ fail "paths.switch: a path such as /o8, no slash at the end" }}{{ end -}}
{{- /* A cookie for a domain the hostname isn't in is refused by browsers: /auth/... would redirect forever */ -}}
{{- if $d }}{{ range .Values.hostnames }}
{{- if not (or (eq . $d) (hasSuffix (printf ".%s" $d) .)) }}{{ fail (printf "cookie.domain %s doesn't cover the hostname %s" $d .) }}{{ end -}}
{{- end }}{{ end -}}
{{- $domain := ternary (printf " Domain=%s;" $d) "" (ne $d "") -}}
{{- $flags := "Secure; HttpOnly; SameSite=Lax" -}}
{{- $set := printf "%s=%s; Path=/;%s Max-Age=31536000; %s" $c.name $c.value $domain $flags -}}
{{- $clear := printf "%s=; Path=/;%s Max-Age=0; %s" $c.name $domain $flags -}}
{{- /* With a domain: also drop the same cookie set without one, else the older of the two wins */ -}}
{{- $clearHost := "" -}}
{{- if $d }}{{ $clearHost = printf "%s=; Path=/; Max-Age=0; %s" $c.name $flags }}{{ end -}}
map $cookie_{{ $c.name }} $o8_now {
  "{{ $c.value }}" "o8";
  default "Open WebUI";
}
map $cookie_{{ $c.name }} $o8_flip {
  "{{ $c.value }}" "{{ $clear }}";
  default "{{ $set }}";
}
server {
  listen 8080;
  # Relative redirects: nginx would otherwise build https://<host>:8080/ from its own port.
  absolute_redirect off;
  add_header Cache-Control "no-store" always;   # for answers without headers of their own, e.g. 404
  # Clear-Site-Data: OWUI and o8 share URLs such as /, and browsers cache by URL, not by cookie.
  location = {{ $p }} {
    default_type text/html;
    charset utf-8;
    add_header Cache-Control "no-store" always;
    return 200 "<!doctype html><html lang='en'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'><title>OWUI / o8 switch</title><style>body{font:16px/1.5 system-ui,sans-serif;max-width:36rem;margin:3rem auto;padding:0 1rem}a.b{display:inline-block;padding:.5rem 1rem;border:1px solid #888;border-radius:6px;text-decoration:none;margin:.25rem .5rem .25rem 0}</style></head><body><h1>Open WebUI or o8</h1><p>This browser is on <b>$o8_now</b>.</p><p><a class='b' href='{{ $p }}/on'>Use o8</a><a class='b' href='{{ $p }}/off'>Use Open WebUI</a></p><p>Drag this link to your bookmarks bar to switch with one click:</p><p><a class='b' href='{{ $p }}/toggle'>OWUI &#8644; o8</a></p><p>Use our services on several hosts? This one works on any of them: it toggles whichever site you are on:</p><p><a class='b' href='javascript:location.pathname=&#39;{{ $p }}/toggle&#39;'>OWUI &#8644; o8 (any host)</a></p><p>Bookmarks bar hidden? Show it with Ctrl+Shift+B (Cmd+Shift+B on a Mac) in Chrome, Edge, Firefox and Safari, then drag the link onto it.</p></body></html>";
  }
  # The query is kept: both apps add a one-time sign-in ticket (?handoff=) when they send people here.
  {{- range $path, $cookie := dict "toggle" "$o8_flip" "on" $set "off" $clear }}
  location = {{ $p }}/{{ $path }} {
    add_header Set-Cookie "{{ $cookie }}" always;
    {{- with $clearHost }}
    add_header Set-Cookie "{{ . }}" always;
    {{- end }}
    add_header Cache-Control "no-store" always;
    add_header Clear-Site-Data '"cache"' always;
    return 302 /$is_args$args;
  }
  {{- end }}
  # o8 pages opened from an e-mail without the cookie: set it, then the same URL again, which o8 now answers.
  {{- range .Values.paths.o8AuthPages | default list | uniq }}
  {{- if not (regexMatch "^/[A-Za-z0-9_./-]+$" .) }}{{ fail (printf "paths.o8AuthPages: %s is not a plain path" .) }}{{ end }}
  location ^~ {{ . }} {
    add_header Set-Cookie "{{ $set }}" always;
    {{- with $clearHost }}
    add_header Set-Cookie "{{ . }}" always;
    {{- end }}
    add_header Cache-Control "no-store" always;
    add_header Clear-Site-Data '"cache"' always;
    if ($request_uri ~ "^//") { return 400; }   # never redirect to another host
    return 302 $request_uri;
  }
  {{- end }}
  location = /healthz { return 200 "ok\n"; }
  location / { return 404; }
}
{{- end }}
