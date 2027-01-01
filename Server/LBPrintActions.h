// Labels printed (docs/STOCK.md, Labels), as the server's OData actions
// bound to the printer: the devices ask, the server prints.
//
//   POST Printers(<id>)/Default.PrintLabels {Locations?: ["<id>", ...],
//        Units?: ["<id>", ...], Places?: ["<id>", ...]}
//                                               the labels, to be stuck on
//   POST Printers(<id>)/Default.TestPrint       nothing (204): a label that
//                                               says it is a test
//
//   POST Locations(<id>)/Default.TakeCode {Code: "...", From?: "<id>"}
//        (StockUnits and FunctionalLocations too)   nothing (204): the code
//                                               is its, taken from the thing
//                                               From, which has none then
//
//   POST Locations(<id>)/Default.MakeCode
//        (StockUnits and FunctionalLocations too)   nothing (204): it has
//                                               a code, the next of its
//                                               kind's where it had none
//
// Each thing that has no code is given the next of its kind's pool first
// (LBTags.h), and that is saved by itself. One request prints at a time, so
// that no code is ever printed for two. The labels are kept as printed once the
// print server has taken them: where it does not, the action is refused
// (400, its words), and no label is kept: printed again, each has the code
// it was given. Who may is the permissions': call.<Name>, and of each
// thing a label or a code is of, its relation labeller (who works there:
// its labels printed) or tagger (who is responsible for it: its code given
// or taken). A code on another thing than From says, or on one where From
// is not given, is not taken: whoever asks has seen what it is on.

#pragma once
#import <ODataService/ODataService.h>
#import "LBLabels.h"
#import "LBLabelReport.h"
#import "LBPrintQueue.h"

NS_ASSUME_NONNULL_BEGIN

// What the server prints with, set as it starts (LBServer.m): the label's
// report, and where it may print.
FOUNDATION_EXPORT void LBSetUpPrinting(LBLabelReport *report, LBPrintAllowance *allowance);

@protocol LBPrinterActions <ODataActions>
- (nullable NSArray<Label *> *)printLabelsWithLocations:(nullable NSArray *)locations units:(nullable NSArray *)units
                                           places:(nullable NSArray *)places reply:(ODataReply *)reply;
- (void)testPrint:(ODataReply *)reply;
@end

@interface Printer (LBPrintActions) <LBPrinterActions>
@end

@protocol LBCodeActions <ODataActions>
- (void)takeCodeWithCode:(NSString *)code from:(nullable NSString *)from reply:(ODataReply *)reply;
- (void)makeCode:(ODataReply *)reply;
@end

@interface Location (LBCodeActions) <LBCodeActions>
@end
@interface StockUnit (LBCodeActions) <LBCodeActions>
@end
@interface FunctionalLocation (LBCodeActions) <LBCodeActions>
@end

NS_ASSUME_NONNULL_END
