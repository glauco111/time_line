# Quem Veio Primeiro? ⏳

O jogo da linha do tempo: crie uma sala, chame os amigos e coloquem fatos históricos em ordem.

**Jogue agora: [quemveioprimeiro.com.br](https://quemveioprimeiro.com.br/)** · [APK para Android](https://github.com/glauco111/time_line/releases)

![Quem Veio Primeiro?](branding/web/previa.png)

A ideia surgiu num churrasco em família.

## Como jogar
1. Um jogador cria a sala, escolhe de 3 a 10 rodadas e passa o código para os outros (mínimo de 2 jogadores).
2. Quando todos estiverem prontos, cada um recebe os mesmos 6 fatos.
3. Arraste: o mais antigo em cima, o mais recente embaixo. São 60 segundos.
4. Cada fato na posição certa vale 1 ponto. No empate, fica na frente quem somou menos tempo de resposta.

## Recursos
- Cada um no seu aparelho: web (inclusive iPhone) ou Android
- 50 cartas, 300 fatos
- Comparação entre "Minhas Respostas" e "Ordem Correta"
- Reconexão automática para quem sai do app por um momento
- Modo de rede local, sem internet (somente Android)

## Como funciona
Feito em [Flutter](https://flutter.dev). A sala roda no aparelho do anfitrião; no modo online, as mensagens passam por um broker MQTT público.

| Caminho | Conteúdo |
|---|---|
| `lib/game/room.dart` | Regras da partida, sem dependência de rede |
| `lib/net/` | Conexão online (MQTT) e rede local (TCP) |
| `lib/main.dart`, `lib/ui.dart` | Telas e componentes |
| `lib/cards.dart` | Cartas e datas |
| `branding/` | Ícones e imagem de prévia |
| `e2e/` | Partida simulada com 5 jogadores (Playwright) |

## Rodando localmente
```bash
flutter create . --platforms=android,web --org br.com.glauco
rm -f test/widget_test.dart
flutter pub get
flutter run
```
As pastas `android/` e `web/` são geradas, não versionadas. Ícones, nome, permissão de internet e demais ajustes são aplicados em [`.github/workflows/apk.yml`](.github/workflows/apk.yml).

## Testes
```bash
flutter test --exclude-tags online   # regras, cartas e telas
flutter test test/online_test.dart   # partida real pelo broker
```
Cada push na `main` testa, publica o site e gera um APK.

## Limitações
- O broker público serve para testes: não há garantia de disponibilidade, e as mensagens (como apelidos) podem ser lidas por terceiros. Não use dados pessoais como apelido.
- Se o anfitrião sair e não voltar, a partida acaba.

## Contribuindo
Achou uma data errada? [Abra uma issue](https://github.com/glauco111/time_line/issues).

## Créditos
Desenvolvido por Glauco Martins Pinto, com apoio do Claude (IA).
Fontes: [Fredoka](assets/fonts/LICENSE_FONT) e [Luckiest Guy](assets/fonts/LICENSE_LUCKIEST_GUY), com as respectivas licenças.
