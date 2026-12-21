# yunk-loader-updates

Atualizações automáticas do **YUNK Loader** (painel `yf_core.dll`).

- `latest.json` — versão atual, tamanho, SHA-256 e link do `yf_core.dll`.
- **Releases** — o asset `yf_core.dll` usado pelo loader (`releases/latest/download/yf_core.dll`).

O loader consulta o `latest.json` da branch `main`, compara o SHA-256 com a DLL local e baixa o asset do release quando há versão nova.
