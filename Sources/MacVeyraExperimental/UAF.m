// Adaptado de RemoveMacAI (Sources/UAF/UAF.m), MIT © 2026 omlahore; mapeamento original
// de pared (github.com/4evy/pared), MIT © 2026 4evy. Ver THIRD_PARTY_NOTICES.md.
#import "MacVeyraExperimental.h"
#import <dlfcn.h>
#import <objc/runtime.h>

static NSString *const kFramework =
    @"/System/Library/PrivateFrameworks/UnifiedAssetFramework.framework/UnifiedAssetFramework";
static NSString *const kService = @"com.apple.siri.uaf.subscription.service";
// A partir do macOS 27.3 apenas clientes assinados pela Apple usam kService; o serviço do
// siriknowledged aceita as mesmas operações e as repassa (relato de RemoveMacAI #123).
static NSString *const kUserService = @"com.apple.siri.uaf.service";

@interface NSObject (MVUAFPrivate)
+ (id)defaultManager;
+ (NSXPCInterface *)defaultInterface;
+ (id)latestStatusForClients:(NSString *)name error:(NSError **)error;
+ (id)generateInformationWithError:(NSError **)error;
- (id)getAssetSet:(NSString *)name;
- (NSString *)autoAssetType;
- (int64_t)downloadedFilesystemBytes;
- (oneway void)operationWithConfig:(NSDictionary *)configuration
                        completion:(void (^)(NSError *_Nullable))completion;
@end

static NSError *MVError(NSString *message) {
  return [NSError errorWithDomain:@"com.anglersondev.debloatcore.experimental" code:1
                         userInfo:@{NSLocalizedDescriptionKey : message}];
}

BOOL MVUAFLoad(void) { return dlopen(kFramework.fileSystemRepresentation, RTLD_NOW) != NULL; }

NSString *MVUAFAssetType(NSString *assetSet) {
  Class manager = NSClassFromString(@"UAFConfigurationManager");
  if (![manager respondsToSelector:@selector(defaultManager)]) return nil;
  id m = [manager defaultManager];
  if (![m respondsToSelector:@selector(getAssetSet:)]) return nil;
  id set = [m getAssetSet:assetSet];
  if (![set respondsToSelector:@selector(autoAssetType)]) return nil;
  id type = [set autoAssetType];
  return [type isKindOfClass:NSString.class] ? type : nil;
}

int64_t MVUAFDownloadedBytes(NSString *assetSet, NSError **error) {
  Class manager = NSClassFromString(@"UAFAutoAssetManager");
  if (![manager respondsToSelector:@selector(latestStatusForClients:error:)]) {
    if (error) *error = MVError(@"interface de status de assets indisponível");
    return -1;
  }
  id status = [manager latestStatusForClients:assetSet error:error];
  if (![status respondsToSelector:@selector(downloadedFilesystemBytes)]) return -1;
  return [status downloadedFilesystemBytes];
}

NSDictionary *MVUAFInformation(NSError **error) {
  Class manager = NSClassFromString(@"UAFAssetSetManager");
  if (![manager respondsToSelector:@selector(generateInformationWithError:)]) {
    if (error) *error = MVError(@"interface de inventário indisponível");
    return nil;
  }
  id info = [manager generateInformationWithError:error];
  if ([info isKindOfClass:NSString.class]) {
    info = [NSJSONSerialization JSONObjectWithData:[info dataUsingEncoding:NSUTF8StringEncoding] options:0 error:error];
  }
  if ([info isKindOfClass:NSDictionary.class]) return info;
  if (error && !*error) *error = MVError(@"inventário em formato inesperado");
  return nil;
}

BOOL MVUAFRefusedConnection(NSError *error) {
  return [error.domain isEqualToString:NSCocoaErrorDomain] &&
         (error.code == NSXPCConnectionInterrupted || error.code == NSXPCConnectionInvalid);
}

static void Reset(NSString *service, NSArray<NSString *> *assetSets, void (^completion)(NSError *)) {
  Class interfaceClass = NSClassFromString(@"UAFXPCProxyServiceInterface");
  if (![interfaceClass respondsToSelector:@selector(defaultInterface)]) {
    completion(MVError(@"interface do serviço de assets indisponível"));
    return;
  }
  NSXPCConnection *connection = [[NSXPCConnection alloc] initWithMachServiceName:service options:0];
  connection.remoteObjectInterface = [interfaceClass defaultInterface];
  [connection resume];
  __block BOOL done = NO;
  void (^finish)(NSError *) = ^(NSError *e) {
    @synchronized(connection) {
      if (done) return;
      done = YES;
    }
    [connection invalidate];
    completion(e);
  };
  SEL operation = @selector(operationWithConfig:completion:);
  Protocol *protocol = connection.remoteObjectInterface.protocol;
  if (protocol_getMethodDescription(protocol, operation, YES, YES).name == NULL &&
      protocol_getMethodDescription(protocol, operation, NO, YES).name == NULL) {
    finish(MVError(@"o serviço de assets não aceita operações"));
    return;
  }
  id proxy = [connection remoteObjectProxyWithErrorHandler:^(NSError *e) { finish(e); }];
  [proxy operationWithConfig:@{@"Operation" : @"ResetAssetSets", @"AssetSets" : [assetSets copy]}
                  completion:^(NSError *e) { finish(e); }];
}

void MVUAFResetAssetSets(NSArray<NSString *> *assetSets, void (^completion)(NSError *)) {
  if (assetSets.count == 0) {
    completion(MVError(@"recusado: lista vazia de conjuntos"));
    return;
  }
  Reset(kService, assetSets, ^(NSError *e) {
    if (MVUAFRefusedConnection(e)) {
      Reset(kUserService, assetSets, completion);
    } else {
      completion(e);
    }
  });
}
