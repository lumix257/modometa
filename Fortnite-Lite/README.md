# Fortnite Lite

Projeto fan-made original de battle royale em 3D, feito em Godot 4.4 com Compatibility Renderer. Não é um produto oficial da Epic Games e não usa arquivos proprietários do Fortnite.

## O que já está implementado nesta build

- Mundo com **7 ilhas**, oceano, praias, pontes, vila central, pontos de interesse e vegetação.
- Personagem em terceira pessoa com cinco modelos 3D rigados CC0 e **nove aparências** (modelos + variações de cor).
- Animações importadas do esqueleto: idle, caminhada, corrida, pulo, disparo, recarga, comemoração, interação, arremesso e morte (dependendo do clipe disponível no personagem).
- 12 bots com patrulha, perseguição, movimentação, ataque com linha de visão e estados de morte.
- Rifle, shotgun e SMG com dano/alcance/ritmo distintos, mira, pente, munição reserva, recarga e feedback visual/sonoro.
- Baús espalhados pelas ilhas com munição, vida e materiais.
- Construção de paredes, pisos e rampas com limite e custo de materiais.
- Tempestade que fecha durante uma partida de até 20 minutos.
- Menu inicial, pausa, HUD, mira central, contagem de eliminações e tela de vitória/eliminação.
- Efeitos de disparo, construção, baú e impacto gerados proceduralmente, sem depender de áudio protegido.

## Controles

| Tecla / botão | Ação |
|---|---|
| WASD | Mover |
| Mouse | Olhar |
| Clique esquerdo | Atirar |
| Clique direito | Mirar |
| Shift | Correr |
| Ctrl | Agachar |
| Espaço | Pular |
| 1 / 2 / 3 | Rifle / Shotgun / SMG |
| R | Recarregar |
| Q | Construir |
| Z | Trocar parede / piso / rampa |
| E | Abrir baú próximo |
| G | Próximo emote |
| F1–F9 | Trocar aparência |
| Esc | Pausar / liberar o cursor |

## Desempenho

O projeto usa o renderer Compatibility, sem sombras dinâmicas, modelos low-poly, um mapa compacto e 12 bots. A configuração padrão é 1280×720. **30 FPS é a meta de projeto no Celeron N4000/UHD 600, não uma garantia**: o desempenho real depende da memória disponível, driver gráfico, resolução e efeitos do sistema.

## Gerar AppImage

O workflow em .github/workflows/fortnite-lite.yml compila em GitHub Actions com templates oficiais do Godot e empacota Fortnite-Lite-x86_64.AppImage. O build pode ser baixado na aba Actions como artefato; a publicação de uma release é feita quando o workflow é iniciado manualmente.

## Assets e licenças

Os modelos de personagens KayKit e os props de Quaternius foram selecionados de pacotes CC0 1.0. Créditos e avisos de licença estão em assets/ASSET_CREDITS.md e assets/ASSET_LICENSES.txt. Nenhum asset é extraído do Fortnite original.

## Estado da versão

Este repositório é um protótipo em desenvolvimento. Antes de chamar qualquer build de release estável, o AppImage precisa compilar e passar pelo teste automatizado de inicialização. Ainda não é uma reprodução integral de Fortnite: não há ônibus de batalha/paraquedas, inventário completo, sistema de loot por raridade, matchmaking ou multiplayer.
