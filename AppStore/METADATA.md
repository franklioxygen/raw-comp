# App Store listing

Texts and answers for App Store Connect. Limits: name and subtitle 30 characters, promotional text 170, keywords 100, description 4000.

## Build and upload

```bash
./scripts/app-store.sh check    # archive and verify, no Apple account needed
./scripts/app-store.sh export   # signed installer package in dist/app-store
./scripts/app-store.sh upload   # send the build to App Store Connect
```

The version comes from `Sources/RawComp/Info.plist`, which `scripts/release.sh` bumps. App Store Connect accepts each build number once.

### With GitHub Actions

The **App Store** workflow runs the same script on GitHub. It needs three repository secrets from an App Store Connect API key with the Admin role:

| Secret | Value |
| --- | --- |
| `ASC_API_KEY_ID` | Key ID |
| `ASC_API_ISSUER_ID` | Issuer ID |
| `ASC_API_KEY_P8_BASE64` | The `.p8` file, encoded with `base64` |

1. Run it with `export`. This signs the build without uploading it, and registers the bundle ID if it is new.
2. Create the app in App Store Connect with the values below. The bundle ID can only be chosen there once it is registered.
3. Run it with `upload`.

Each run adds a development certificate named "Created via API" to the developer account. Revoke old ones from time to time, because Apple limits their number.

## App information

| Field | Value |
| --- | --- |
| Platform | macOS |
| Bundle ID | `com.rawcomp.app` |
| SKU | `rawcomp-mac` |
| Primary language | English (U.S.) |
| Category | Photo & Video, secondary: Graphics & Design |
| Copyright | 2026 Peifan Li |
| Availability | All countries and regions, including China mainland |
| Support URL | https://github.com/franklioxygen/raw-comp/issues |
| Marketing URL | https://github.com/franklioxygen/raw-comp |
| Privacy policy URL | https://github.com/franklioxygen/raw-comp/blob/main/PRIVACY.md |
| App privacy | Data Not Collected |
| Age rating | No to every question |
| Encryption | None (`ITSAppUsesNonExemptEncryption` is `NO`) |
| Content rights | No third-party content that needs a license. The sample photo is CC0. |

## English (U.S.)

### Name

```text
RawComp
```

### Subtitle

```text
Compare photos pixel by pixel
```

### Promotional text

```text
Which export is sharper? What did compression cost? Open your images together, zoom in, and see exactly what differs.
```

### Keywords

```text
image,diff,side by side,raw,exif,histogram,sharpness,noise,before after,photographer,jpeg,delta
```

### Description

```text
See exactly how your photos differ.

RawComp opens 2 to 6 images side by side. Zoom in, and every image moves in step, so you are always looking at the same spot. It is made for photographers, retouchers and anyone who has to choose between nearly identical images.

It only compares. Your files are never changed.

WAYS TO COMPARE
• Side by Side: look at 2, 3, 4 or 6 images at once
• Wipe: drag a divider from one version to the other
• Blink: flip between two images to spot small shifts and retouching
• Difference: everything that is the same turns black, what is left is what changed
• ΔE: find where colors differ to the eye
• Edges, Noise, Luma, Clipping and False Color: judge sharpness, grain, brightness and exposure

ALSO USEFUL
• Lift the shadows or add contrast to all images at once to bring out hidden differences
• Read the histogram, pixel values and camera settings of each image
• Mark a region and see it highlighted in every image
• Save a comparison as a session, or export what you see as PNG or TIFF

SUPPORTED FILES
JPEG, PNG, HEIC, WebP, GIF, TIFF and most camera RAW files, including DNG, CR2, CR3, NEF, ARW, RAF, RW2 and ORF. RAW files are opened with the decoders built into macOS, so support depends on your camera and macOS version.

PRIVATE
No account, no ads, no tracking. Your images never leave your Mac.
```

### What's new

```text
First release on the Mac App Store.
```

## Simplified Chinese

### Name

```text
RawComp
```

### Subtitle

```text
逐像素对比照片差异
```

### Promotional text

```text
哪次导出更锐利？压缩损失了多少细节？把图片放在一起打开并放大，差别一目了然。
```

### Keywords

```text
图片对比,照片对比,看图,修图,摄影,锐度,噪点,直方图,差异,并排,前后对比,画质,压缩,RAW,EXIF
```

### Description

```text
看清照片之间的每一处差别。

RawComp 可以并排打开 2 到 6 张图片。放大后，所有图片同步移动，你看到的始终是同一个位置。适合摄影师、修图师，以及任何需要在几乎一样的图片中做选择的人。

它只做对比，绝不修改你的文件。

对比方式
• 并排：同时查看 2、3、4 或 6 张图片
• 擦除：拖动分隔线，从一个版本过渡到另一个版本
• 闪烁：在两张图片间快速切换，发现细微位移和修饰痕迹
• 差异：相同的部分变成黑色，留下的就是改动
• ΔE：找出人眼能察觉的颜色差别
• 边缘、噪点、亮度、溢出和伪彩色：判断锐度、颗粒、明暗与曝光

更多功能
• 同时提亮所有图片的阴影或增加对比度，让隐藏的差别显现出来
• 查看每张图片的直方图、像素值和相机参数
• 标记一个区域，在所有图片中同步高亮
• 将对比存储为会话，或把当前画面导出为 PNG 或 TIFF

支持的文件
JPEG、PNG、HEIC、WebP、GIF、TIFF，以及大多数相机 RAW 文件，包括 DNG、CR2、CR3、NEF、ARW、RAF、RW2 和 ORF。RAW 文件由 macOS 内置的解码器打开，具体支持情况取决于相机型号和 macOS 版本。

保护隐私
无需账户，没有广告，没有跟踪。图片永远不会离开你的 Mac。
```

### What's new

```text
首次登陆 Mac App Store。
```

## Japanese

### Name

```text
RawComp
```

### Subtitle

```text
写真の違いをピクセル単位で比較
```

### Promotional text

```text
どの書き出しがいちばんシャープ？圧縮で何が失われた？画像をまとめて開いて拡大すれば、違いがひと目でわかります。
```

### Keywords

```text
画像比較,並べて比較,差分,ビフォーアフター,現像,レタッチ,カメラ,RAW,EXIF,ヒストグラム,ノイズ,解像感,画質,圧縮,JPEG,色差
```

### Description

```text
写真のどこが違うのか、正確に見極められます。

RawComp は 2～6 枚の画像を並べて開きます。拡大するとすべての画像が連動して動くので、いつも同じ場所を見比べられます。フォトグラファーやレタッチャーをはじめ、ほとんど同じに見える画像から 1 枚を選ぶすべての人のためのアプリです。

できるのは比較だけ。元のファイルを変更することはありません。

比較の方法
• 並べて表示：2、3、4、6 枚の画像を同時に表示
• ワイプ：境界線をドラッグして、一方の画像からもう一方へ切り替え
• ブリンク：2 枚の画像を交互に表示し、わずかなずれや修整の跡を発見
• 差分：同じ部分は黒くなり、変わったところだけが残ります
• ΔE：人の目にわかる色の違いを検出
• エッジ、ノイズ、輝度、白飛び・黒つぶれ、疑似カラー：シャープさ、粒状感、明るさ、露出を確認

そのほかの機能
• すべての画像のシャドウを同時に持ち上げたり、コントラストを強めたりして、隠れた違いを見やすく
• 各画像のヒストグラム、ピクセル値、撮影情報を表示
• 範囲を指定すると、すべての画像の同じ場所を強調表示
• 比較の状態をセッションとして保存、表示中の画面を PNG または TIFF で書き出し

対応ファイル
JPEG、PNG、HEIC、WebP、GIF、TIFF と、DNG、CR2、CR3、NEF、ARW、RAF、RW2、ORF を含むほとんどのカメラの RAW ファイル。RAW ファイルは macOS に内蔵のデコーダで開くため、対応状況はカメラの機種と macOS のバージョンによって異なります。

プライバシー
アカウント不要、広告なし、トラッキングなし。画像が Mac の外に出ることはありません。
```

### What's new

```text
Mac App Store での最初のリリースです。
```

## Korean

### Name

```text
RawComp
```

### Subtitle

```text
사진의 차이를 픽셀 단위로 비교
```

### Promotional text

```text
어떤 내보내기가 더 선명할까요? 압축으로 무엇이 사라졌을까요? 이미지를 함께 열고 확대하면 차이가 한눈에 보입니다.
```

### Keywords

```text
이미지비교,사진비교,나란히,전후비교,보정,리터칭,카메라,RAW,EXIF,히스토그램,노이즈,선명도,화질,압축,JPEG,색차
```

### Description

```text
사진이 어디가 어떻게 다른지 정확하게 확인하세요.

RawComp는 2~6장의 이미지를 나란히 엽니다. 확대하면 모든 이미지가 함께 움직이므로 언제나 같은 위치를 비교할 수 있습니다. 사진가와 리터처, 그리고 거의 똑같아 보이는 이미지 중 하나를 골라야 하는 모든 사람을 위한 앱입니다.

비교만 합니다. 원본 파일은 절대 변경하지 않습니다.

비교 방법
• 나란히: 2, 3, 4, 6장의 이미지를 한 번에 보기
• 와이프: 경계선을 드래그해 한 버전에서 다른 버전으로 전환
• 깜박임: 두 이미지를 번갈아 보며 미세한 위치 변화와 보정 흔적 찾기
• 차이: 같은 부분은 검은색이 되고 달라진 부분만 남습니다
• ΔE: 사람의 눈에 보이는 색상 차이 찾기
• 가장자리, 노이즈, 휘도, 클리핑, 가색상: 선명도, 입자, 밝기, 노출 판단

그 밖의 기능
• 모든 이미지의 섀도를 한꺼번에 밝히거나 대비를 높여 숨은 차이 드러내기
• 이미지별 히스토그램, 픽셀 값, 촬영 정보 확인
• 영역을 지정하면 모든 이미지의 같은 위치를 강조 표시
• 비교를 세션으로 저장하거나 보이는 화면을 PNG 또는 TIFF로 내보내기

지원 파일
JPEG, PNG, HEIC, WebP, GIF, TIFF와 DNG, CR2, CR3, NEF, ARW, RAF, RW2, ORF를 포함한 대부분의 카메라 RAW 파일. RAW 파일은 macOS에 내장된 디코더로 열기 때문에 지원 여부는 카메라와 macOS 버전에 따라 다릅니다.

개인정보 보호
계정도, 광고도, 추적도 없습니다. 이미지는 Mac 밖으로 나가지 않습니다.
```

### What's new

```text
Mac App Store 첫 출시 버전입니다.
```

## German

### Name

```text
RawComp
```

### Subtitle

```text
Fotos pixelgenau vergleichen
```

### Promotional text

```text
Welcher Export ist schärfer? Was hat die Komprimierung gekostet? Öffne deine Bilder zusammen, zoome hinein und sieh genau, worin sie sich unterscheiden.
```

### Keywords

```text
bildvergleich,nebeneinander,unterschied,raw,exif,histogramm,schärfe,rauschen,vorher nachher,jpeg
```

### Description

```text
Sieh genau, worin sich deine Fotos unterscheiden.

RawComp öffnet 2 bis 6 Bilder nebeneinander. Beim Zoomen bewegen sich alle Bilder gemeinsam, sodass du immer dieselbe Stelle siehst. Gemacht für alle, die fotografieren, retuschieren oder sich zwischen fast identischen Bildern entscheiden müssen.

RawComp vergleicht nur. Deine Dateien werden nie verändert.

SO KANNST DU VERGLEICHEN
• Nebeneinander: 2, 3, 4 oder 6 Bilder gleichzeitig ansehen
• Wischen: eine Trennlinie von einer Version zur anderen ziehen
• Blinken: zwischen zwei Bildern wechseln und kleine Verschiebungen oder Retuschen entdecken
• Differenz: Gleiches wird schwarz, übrig bleibt, was sich geändert hat
• ΔE: Farbunterschiede finden, die das Auge wahrnimmt
• Kanten, Rauschen, Helligkeit, Beschnitt und Falschfarben: Schärfe, Korn, Helligkeit und Belichtung beurteilen

AUSSERDEM PRAKTISCH
• Tiefen aufhellen oder den Kontrast erhöhen, in allen Bildern zugleich, um verborgene Unterschiede sichtbar zu machen
• Histogramm, Pixelwerte und Kameraeinstellungen jedes Bildes ablesen
• Einen Bereich markieren und ihn in allen Bildern hervorgehoben sehen
• Einen Vergleich als Sitzung sichern oder die aktuelle Ansicht als PNG oder TIFF exportieren

UNTERSTÜTZTE DATEIEN
JPEG, PNG, HEIC, WebP, GIF, TIFF und die meisten RAW-Dateien von Kameras, darunter DNG, CR2, CR3, NEF, ARW, RAF, RW2 und ORF. RAW-Dateien werden mit den in macOS integrierten Decodern geöffnet. Die Unterstützung hängt daher von deiner Kamera und der macOS-Version ab.

PRIVAT
Kein Account, keine Werbung, kein Tracking. Deine Bilder verlassen nie deinen Mac.
```

### What's new

```text
Erste Version im Mac App Store.
```

## French

### Name

```text
RawComp
```

### Subtitle

```text
Comparez vos photos au pixel
```

### Promotional text

```text
Quel export est le plus net ? Qu’a coûté la compression ? Ouvrez vos images ensemble, zoomez et voyez exactement ce qui change.
```

### Keywords

```text
image,différence,côte à côte,raw,exif,histogramme,netteté,bruit,avant après,photographe,retouche
```

### Description

```text
Voyez exactement en quoi vos photos diffèrent.

RawComp ouvre de 2 à 6 images côte à côte. Quand vous zoomez, toutes les images se déplacent ensemble : vous regardez toujours le même endroit. L’app est conçue pour les photographes, les retoucheurs et tous ceux qui doivent choisir entre des images presque identiques.

Elle ne fait que comparer. Vos fichiers ne sont jamais modifiés.

COMMENT COMPARER
• Côte à côte : affichez 2, 3, 4 ou 6 images à la fois
• Volet : faites glisser une séparation d’une version à l’autre
• Alternance : passez d’une image à l’autre pour repérer les petits décalages et les retouches
• Différence : tout ce qui est identique devient noir, seul ce qui a changé reste visible
• ΔE : trouvez les écarts de couleur visibles à l’œil
• Contours, Bruit, Luminosité, Écrêtage et Fausses couleurs : évaluez la netteté, le grain, la luminosité et l’exposition

ÉGALEMENT UTILE
• Éclaircissez les ombres ou augmentez le contraste de toutes les images à la fois pour révéler les différences cachées
• Consultez l’histogramme, les valeurs des pixels et les réglages de prise de vue de chaque image
• Délimitez une zone et retrouvez-la en évidence dans toutes les images
• Enregistrez une comparaison comme session, ou exportez l’affichage en PNG ou en TIFF

FICHIERS PRIS EN CHARGE
JPEG, PNG, HEIC, WebP, GIF, TIFF et la plupart des fichiers RAW, dont DNG, CR2, CR3, NEF, ARW, RAF, RW2 et ORF. Les fichiers RAW sont ouverts avec les décodeurs intégrés à macOS : la prise en charge dépend donc de votre appareil photo et de la version de macOS.

CONFIDENTIEL
Pas de compte, pas de publicité, pas de suivi. Vos images ne quittent jamais votre Mac.
```

### What's new

```text
Première version sur le Mac App Store.
```

## Spanish (Spain)

### Name

```text
RawComp
```

### Subtitle

```text
Compara fotos píxel a píxel
```

### Promotional text

```text
¿Qué exportación es más nítida? ¿Qué se perdió al comprimir? Abre tus imágenes juntas, amplíalas y ve exactamente en qué se diferencian.
```

### Keywords

```text
imagen,diferencia,lado a lado,raw,exif,histograma,nitidez,ruido,antes después,fotógrafo,retoque,jpeg
```

### Description

```text
Descubre exactamente en qué se diferencian tus fotos.

RawComp abre de 2 a 6 imágenes lado a lado. Al ampliar, todas las imágenes se mueven a la vez, así que siempre ves el mismo punto. Está pensada para fotógrafos, retocadores y cualquiera que tenga que elegir entre imágenes casi idénticas.

Solo compara. Tus archivos nunca se modifican.

FORMAS DE COMPARAR
• Lado a lado: mira 2, 3, 4 o 6 imágenes a la vez
• Cortinilla: arrastra un divisor de una versión a la otra
• Parpadeo: alterna entre dos imágenes para detectar pequeños desplazamientos y retoques
• Diferencia: todo lo que es igual se vuelve negro y solo queda lo que ha cambiado
• ΔE: encuentra las diferencias de color que percibe el ojo
• Bordes, Ruido, Luminancia, Recorte y Falso color: valora la nitidez, el grano, el brillo y la exposición

TAMBIÉN ÚTIL
• Aclara las sombras o aumenta el contraste de todas las imágenes a la vez para sacar a la luz diferencias ocultas
• Consulta el histograma, los valores de los píxeles y los ajustes de cámara de cada imagen
• Marca una zona y mírala resaltada en todas las imágenes
• Guarda una comparación como sesión o exporta lo que ves en PNG o TIFF

ARCHIVOS COMPATIBLES
JPEG, PNG, HEIC, WebP, GIF, TIFF y la mayoría de los archivos RAW de cámara, incluidos DNG, CR2, CR3, NEF, ARW, RAF, RW2 y ORF. Los archivos RAW se abren con los decodificadores integrados en macOS, por lo que la compatibilidad depende de tu cámara y de la versión de macOS.

PRIVADA
Sin cuenta, sin anuncios y sin rastreo. Tus imágenes nunca salen de tu Mac.
```

### What's new

```text
Primera versión en el Mac App Store.
```

## Italian

### Name

```text
RawComp
```

### Subtitle

```text
Confronta foto pixel per pixel
```

### Promotional text

```text
Quale esportazione è più nitida? Quanto è costata la compressione? Apri le tue immagini insieme, ingrandiscile e scopri esattamente cosa cambia.
```

### Keywords

```text
immagini,differenza,affiancate,raw,exif,istogramma,nitidezza,rumore,prima dopo,fotografo,ritocco
```

### Description

```text
Scopri esattamente in cosa differiscono le tue foto.

RawComp apre da 2 a 6 immagini affiancate. Quando ingrandisci, tutte le immagini si muovono insieme, così guardi sempre lo stesso punto. È pensata per fotografi, ritoccatori e chiunque debba scegliere tra immagini quasi identiche.

Fa solo confronti. I tuoi file non vengono mai modificati.

MODI DI CONFRONTARE
• Affiancate: guarda 2, 3, 4 o 6 immagini alla volta
• Tendina: trascina un divisore da una versione all’altra
• Alternanza: passa da un’immagine all’altra per notare piccoli spostamenti e ritocchi
• Differenza: tutto ciò che è uguale diventa nero, resta solo ciò che è cambiato
• ΔE: trova le differenze di colore visibili all’occhio
• Bordi, Rumore, Luminanza, Taglio toni e Falsi colori: valuta nitidezza, grana, luminosità ed esposizione

ALTRE FUNZIONI UTILI
• Schiarisci le ombre o aumenta il contrasto di tutte le immagini insieme per far emergere le differenze nascoste
• Leggi l’istogramma, i valori dei pixel e le impostazioni di scatto di ogni immagine
• Seleziona un’area e guardala evidenziata in tutte le immagini
• Salva un confronto come sessione o esporta ciò che vedi in PNG o TIFF

FILE SUPPORTATI
JPEG, PNG, HEIC, WebP, GIF, TIFF e la maggior parte dei file RAW delle fotocamere, tra cui DNG, CR2, CR3, NEF, ARW, RAF, RW2 e ORF. I file RAW vengono aperti con i decodificatori integrati in macOS, quindi il supporto dipende dalla fotocamera e dalla versione di macOS.

PRIVATA
Nessun account, nessuna pubblicità, nessun tracciamento. Le tue immagini non lasciano mai il tuo Mac.
```

### What's new

```text
Prima versione sul Mac App Store.
```

## Portuguese (Brazil)

### Name

```text
RawComp
```

### Subtitle

```text
Compare fotos pixel a pixel
```

### Promotional text

```text
Qual exportação ficou mais nítida? O que a compressão custou? Abra suas imagens juntas, amplie e veja exatamente o que muda.
```

### Keywords

```text
imagem,diferença,lado a lado,raw,exif,histograma,nitidez,ruído,antes depois,fotógrafo,retoque,jpeg
```

### Description

```text
Veja exatamente em que suas fotos são diferentes.

O RawComp abre de 2 a 6 imagens lado a lado. Ao ampliar, todas as imagens se movem juntas, e você sempre vê o mesmo ponto. Foi feito para fotógrafos, retocadores e qualquer pessoa que precise escolher entre imagens quase idênticas.

Ele só compara. Seus arquivos nunca são alterados.

FORMAS DE COMPARAR
• Lado a lado: veja 2, 3, 4 ou 6 imagens ao mesmo tempo
• Cortina: arraste um divisor de uma versão para a outra
• Alternar: troque entre duas imagens para notar pequenos deslocamentos e retoques
• Diferença: tudo o que é igual fica preto, e sobra só o que mudou
• ΔE: encontre diferenças de cor visíveis a olho nu
• Bordas, Ruído, Luminância, Estouro e Cor falsa: avalie nitidez, granulação, brilho e exposição

TAMBÉM ÚTIL
• Clareie as sombras ou aumente o contraste de todas as imagens de uma vez para revelar diferenças escondidas
• Consulte o histograma, os valores dos pixels e os ajustes de câmera de cada imagem
• Marque uma região e veja-a destacada em todas as imagens
• Salve uma comparação como sessão ou exporte o que você vê em PNG ou TIFF

ARQUIVOS COMPATÍVEIS
JPEG, PNG, HEIC, WebP, GIF, TIFF e a maioria dos arquivos RAW de câmeras, incluindo DNG, CR2, CR3, NEF, ARW, RAF, RW2 e ORF. Os arquivos RAW são abertos com os decodificadores integrados ao macOS, então a compatibilidade depende da sua câmera e da versão do macOS.

PRIVADO
Sem conta, sem anúncios, sem rastreamento. Suas imagens nunca saem do seu Mac.
```

### What's new

```text
Primeira versão na Mac App Store.
```

## Notes for App Review

```text
No account or purchase is needed.

To try the app without your own photos, click "Open Sample Images" in the welcome screen or choose File > Open Sample Images. Then switch views in the bar above the images and press Command-1 to zoom to 100%.

The app reads only files the user opens or drops into the window. It keeps security-scoped bookmarks for them so that the last comparison and recent sessions can be opened again after a relaunch. It makes no network connections.
```
