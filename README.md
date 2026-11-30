# ClipShelf

Gerenciador de histórico da área de transferência para macOS, na barra de menu. Equivalente ao `Win+V` do Windows.

- Histórico de texto e imagens (até 300 itens, persistido em disco)
- Busca por conteúdo ou nome do app de origem
- Fixar itens, apagar, atalhos `⌘1–9` para colar direto
- Cola no app ativo ao selecionar
- Ignora itens marcados como sensíveis (1Password, Bitwarden etc.)

Requer macOS 14 ou superior. Funciona em Apple Silicon e Intel.

## Instalação

### Pelo zip (Releases)

1. Baixe `ClipShelf.zip` e descompacte.
2. Mova `ClipShelf.app` para `/Applications`.
3. O app não é notarizado, então o macOS bloqueia a primeira abertura. Rode no terminal:
   ```bash
   xattr -cr /Applications/ClipShelf.app
   ```
   Ou abra em Ajustes do Sistema → Privacidade e Segurança → **Abrir mesmo assim**.
4. Abra o app. O ícone de prancheta aparece na barra de menu.

### Compilando

Requer Swift 5.9+ (`xcode-select --install`).

```bash
git clone https://github.com/felipeArnold/clipshelf-mac.git
cd clipshelf-mac
./build.sh
open build/ClipShelf.app
```

O script gera um app universal em `build/ClipShelf.app` e o zip em `build/ClipShelf.zip`.

## Atualizações

O ClipShelf consulta a última release do GitHub ao abrir e a cada 6 horas. Quando há versão nova, o
item do menu da barra vira **Atualizar para vX.Y.Z…**. Também dá para clicar em **Verificar
atualizações…** a qualquer momento. Ao confirmar, o app baixa o `ClipShelf.zip` da release, troca o
próprio `.app` e reabre. Se o app não puder se substituir (pasta sem permissão de escrita), abre a
página da release.

Como a assinatura é ad-hoc, o macOS pode pedir a permissão de Acessibilidade de novo após atualizar.

### Publicando uma versão

1. Suba `CFBundleShortVersionString` em `Resources/Info.plist` (ex.: `0.3.0`).
2. `./build.sh`
3. Commit, tag e release com o zip:
   ```bash
   git tag v0.3.0 && git push origin main v0.3.0
   gh release create v0.3.0 build/ClipShelf.zip --title "v0.3.0" --generate-notes
   ```

A tag precisa ser maior que a versão do Info.plist dos apps instalados, e o asset precisa se chamar `ClipShelf.zip`.

## Permissão de Acessibilidade

Para colar automaticamente no app ativo, o ClipShelf simula `⌘V` e precisa de permissão em
Ajustes do Sistema → Privacidade e Segurança → **Acessibilidade**. Sem ela o item é copiado
para a área de transferência, mas você precisa colar manualmente.

Se o app for assinado de forma ad-hoc, o macOS perde a permissão a cada build novo, porque a
identidade vira só o hash do binário. Se parar de colar, remova o ClipShelf da lista e adicione de novo.

Para a permissão sobreviver aos builds e às atualizações, o `build.sh` assina com um certificado
chamado `ClipShelf` quando ele existe no Keychain. Para criar um (uma vez, em Keychain Access →
Assistente de Certificados → Criar um Certificado): nome `ClipShelf`, tipo **Assinatura de Código**.
Outro nome pode ser usado com `CODESIGN_IDENTITY="Nome" ./build.sh`.

## Ícone do site

Ao copiar de um navegador, o item mostra o favicon do site em vez do ícone do navegador. Chrome, Brave,
Edge, Arc, Vivaldi e Opera informam a origem no próprio clipboard. No Safari o ClipShelf lê a URL da
aba ativa por AppleScript, e o macOS pede a permissão de **Automação** na primeira cópia. Sem ela, o
ícone do navegador continua sendo usado. O favicon é baixado direto do site e guardado em cache.

## Uso

| Ação | Atalho |
|---|---|
| Abrir o histórico | `⌃⌘V` |
| Navegar | `↑` `↓` |
| Colar o item selecionado | `↩` ou clique |
| Colar o N-ésimo item | `⌘1` … `⌘9` |
| Fixar / desafixar | `⌘P` |
| Apagar | `⌘⌫` |
| Fechar | `esc` |

O menu da barra permite limpar o histórico (mantém fixados) e abrir o app no login.

Para trocar o atalho global, edite `keyCode` e `modifiers` em `Sources/ClipShelf/AppDelegate.swift`.

## Dados

Histórico e imagens ficam em `~/Library/Application Support/ClipShelf/`. Nada sai da máquina.
