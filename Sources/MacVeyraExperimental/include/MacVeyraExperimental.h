// MacVeyraExperimental — interfaces privadas, isoladas e opcionais.
//
// Adaptado de RemoveMacAI (Sources/UAF), MIT © 2026 omlahore, que credita pared
// (github.com/4evy/pared, MIT © 2026 4evy) pelo mapeamento do Unified Asset Framework.
// Ver THIRD_PARTY_NOTICES.md.
//
// O Unified Asset Framework é PRIVADO. Tudo aqui é resolvido em tempo de execução e falha
// de forma fechada quando uma classe ou seletor não existe. Nada neste módulo é usado
// sem escolha explícita do usuário.
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

BOOL MVUAFLoad(void);
NSString *_Nullable MVUAFAssetType(NSString *assetSet);
/// Bytes em disco de um conjunto, ou -1 quando desconhecido.
int64_t MVUAFDownloadedBytes(NSString *assetSet, NSError *_Nullable *_Nullable error);
/// Inventário do serviço de assets, ou nil quando a interface não existe.
NSDictionary *_Nullable MVUAFInformation(NSError *_Nullable *_Nullable error);
/// Pede a remoção dos modelos baixados dos conjuntos. Lista vazia é recusada
/// (o serviço interpreta lista ausente como "todos os conjuntos").
void MVUAFResetAssetSets(NSArray<NSString *> *assetSets, void (^completion)(NSError *_Nullable error));
BOOL MVUAFRefusedConnection(NSError *_Nullable error);

NS_ASSUME_NONNULL_END
