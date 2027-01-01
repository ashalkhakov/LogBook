// Labels asked for from an app (docs/STOCK.md, Labels): the server prints
// them (Server/LBPrintActions.h), the device never does itself. What is
// here goes up first, so that the server knows what it is to print; the
// labels printed, and the codes made for them, come down after.

#import <Foundation/Foundation.h>
#import "LBLabels.h"

@class LBLocalStore;

NS_ASSUME_NONNULL_BEGIN

@interface LBPrinting : NSObject

- (instancetype)initWithStore:(LBLocalStore *)store;

// The things' labels, printed on the printer. NO, and why: nothing was
// printed. Each waits for the server, the run loop turning meanwhile.
- (BOOL)printLabelsOf:(NSArray<NSManagedObject<LBLabelled> *> *)things on:(Printer *)printer error:(NSError **)error;
// Each of them that has no code given the next of its kind's, by the
// server: for labels this computer prints itself. NO, and why.
- (BOOL)makeCodesOf:(NSArray<NSManagedObject<LBLabelled> *> *)things error:(NSError **)error;
// The code, read off a label already there, given to the thing and saved.
// On something else already, it is moved only where the caller says so,
// having asked: else NO, and what it is on (had). It is moved by the
// server, both at once. NO, and why: nothing changed.
- (BOOL)giveCode:(NSString *)code to:(NSManagedObject<LBLabelled> *)thing moving:(BOOL)moving
          usedBy:(NSManagedObject<LBLabelled> *_Nullable *_Nullable)had error:(NSError **)error;
// A label that says it is a test.
- (BOOL)testPrinter:(Printer *)printer error:(NSError **)error;

@end

NS_ASSUME_NONNULL_END
