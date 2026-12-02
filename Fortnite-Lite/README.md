# Fortnite Lite — Chapter 1 inspired

Projeto fan-made de battle royale offline, em Godot 4.4, com foco em PCs de entrada e partidas solo contra bots. A direção visual e os pontos de interesse são inspirados no Fortnite clássico / Capítulo 1; não é um produto oficial da Epic Games.

## O que esta versão implementa

- Ilha contínua usando o heightmap e minimapa da atualização 7.40 do Capítulo 1, com estradas, biomas de neve/deserto e POIs posicionados pela referência da ilha clássica.
- Entrada por um ônibus aéreo, salto com planador e pouso.
- 12 bots com patrulha, perseguição e combate.
- Personagem low-poly original, 9 paletas de visual e animação procedural leve.
- Rifle, shotgun e SMG, mira, pente, reserva de munição e recarga.
- Baús que geram loot coletável: munição, escudo, cura, materiais e armas.
- Construção de parede, piso e rampa; tempestade; HUD de eliminações, vida, escudo e munição.
- Menu inicial, seleção rápida de aparência, pausa, vitória e eliminação.
- Efeitos sonoros sintetizados e modelos procedurais para reduzir o tamanho do pacote.

## Controles

| Tecla / botão | Ação |
|---|---|
| WASD | Mover / direcionar planador |
| Mouse | Olhar |
| Espaço | Saltar do ônibus / pular |
| Clique esquerdo | Atirar |
| Clique direito | Mirar |
| Shift | Correr |
| Ctrl | Agachar |
| 1 / 2 / 3 | Rifle / Shotgun / SMG |
| R | Recarregar |
| Q | Construir |
| Z | Trocar parede / piso / rampa |
| E | Abrir baú / coletar loot |
| G | Emote |
| F1–F9 | Trocar aparência |
| Esc | Pausar / liberar cursor |

## Perfil de desempenho

- Godot 4.4 Compatibility Renderer (OpenGL).
- Sem sombras dinâmicas ou pós-processamento pesado.
- Vegetação de cenário instanciada por MultiMesh.
- Personagens e props procedurais leves.
- O workflow baixa os dois arquivos de mapa no build e rejeita qualquer AppImage com **800 MB ou mais**.
- A meta é rodar em hardware de entrada; FPS real depende de driver, RAM e resolução. A meta não é uma garantia de 30 FPS no Celeron N4000/UHD 600.

## Compilar

O workflow de build do Fortnite Lite importa, valida e exporta o projeto em GitHub Actions. Cada build é enviado como artefato "Fortnite-Lite-AppImage". Uma execução manual também publica uma GitHub Release quando configurada com uma tag.

## Referências de mapa

O build usa o heightmap e o minimapa comunitário da ilha do Capítulo 1, atualização 7.40, publicados em `Snakey-Systems/FortniteHeightmaps`. A integração baixa esses dois arquivos durante a compilação; eles não ficam duplicados no Git do projeto.

## Limitações honestas desta etapa

Esta é uma recriação fan-made inspirada no Capítulo 1, não uma cópia 1:1 dos arquivos, mapa, personagens ou áudio da Epic. O relevo e minimapa são importados do arquivo comunitário de heightmaps da versão 7.40; personagens, ônibus, construções, loot e efeitos são gerados no próprio projeto. Ainda faltam veículos dirigíveis, animações avançadas, inventário completo por slots, áudio ambiental elaborado e reprodução fiel de todos os POIs/skins históricos.
