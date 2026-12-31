// Labels printed (docs/STOCK.md, Labels), as the server's OData actions
// bound to the catalog's printer: the devices ask, the server prints.
//
//   POST Printers(<id>)/Default.PrintLabels {Locations?: ["<id>", ...],
//        Units?: ["<id>", ...]}                 the labels, to be stuck on
//   POST Printers(<id>)/Default.TestPrint       nothing (204): a label that
//                                               says it is a test
//
// A code is made for each location and unit that has none, in the same
// save. The labels are kept as printed once the print server has taken
// them: where it does not, the action is refused (400, its words), and
// nothing is saved. Who may (the permissions' call.<Name>): the staff of
// any of the catalog's warehouses print, its owner tries a printer out.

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
- (nullable NSArray<Label *> *)printLabelsWithLocations:(nullable NSArray *)locations units:(nullable NSArray *)units reply:(ODataReply *)reply;
- (void)testPrint:(ODataReply *)reply;
@end

@interface Printer (LBPrintActions) <LBPrinterActions>
@end

NS_ASSUME_NONNULL_END
