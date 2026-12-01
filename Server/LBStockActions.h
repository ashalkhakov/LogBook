// The stock procedures (Shared/LBStockProcedures.h) as the server's OData
// actions, bound to what they act on, as LBActions.h binds the reminders'.
// Each is carried out and saved whole, the model's rules checked as for any
// write, or refused (400, the procedure's message) and nothing of it saved.
//
//   POST SaleOrders(<id>)/Default.Confirm      the order (its kits expanded)
//   POST SaleOrders(<id>)/Default.Close, .Cancel, .Reopen
//   POST SaleOrders(<id>)/Default.ExpandKits   the order
//   POST SaleOrders(<id>)/Default.Ship
//        {Lines: {"<line id>": quantity, ...}, From, Day}  the shipment
//   POST SaleOrders(<id>)/Default.Return
//        {Lines: {"<line id>": quantity, ...}, At, Reason, Note?, Day}  the return
//   POST PurchaseOrders(<id>)/Default.Confirm, .Close, .Cancel, .Reopen
//   POST PurchaseOrders(<id>)/Default.Receive
//        {Lines: {"<line id>": quantity, ...}, At, Day}    the receipt
//   POST PurchaseOrders(<id>)/Default.Return
//        {Lines: {"<line id>": quantity, ...}, From, Reason, Note?, Day}  the return
//   POST StockItems(<id>)/Default.Transfer {Quantity, From, To}  the move
//   POST StockItems(<id>)/Default.Adjust
//        {Quantity, At, Reason, Note?}                     the move
//   POST StockItems(<id>)/Default.Assemble
//        {Batches, At, Day, Disassemble?}                  the assembly
//   POST Warehouses(<id>)/Default.Count
//        {Location?, Found: [{Item, Location, Quantity}], Day}  the count
//   POST Warehouses(<id>)/Default.Reorder {Day}            the drafts made
//   POST Users('<email>')/Default.MakeAsset
//        {Name, Make, Model, Kind?, Year?, Fuel?, Serial?, Day?, Price?, Currency?, Seller?,
//         Meter?, Reading?}                                the asset (LBMakeAsset:
//                                                          a vehicle of a vehicle kind,
//                                                          else of the class Kind names,
//                                                          made where there is none;
//                                                          Meter a unit's code, or
//                                                          "none": a vehicle's is the
//                                                          owner's distance unit where
//                                                          none is said, others must say;
//                                                          Reading the meter's when it
//                                                          was acquired)
//
// A location is a reference ({"@odata.id": "Locations(<id>)"}); in Lines
// and Found, ids are as the entity's key, quantities numbers (or decimal
// strings); a day a moment whose UTC day is meant. Who may (the
// permissions' call.<Name>, Logbook.permissions.plist): an order's actions
// its catalog's owner or managers; Ship, Receive, Return, Transfer, Adjust,
// Assemble and Count the staff of the warehouses they are at (keepers or
// managers, each place the parameters name asked here) or the owner;
// Reorder a manager of the warehouse or the owner; MakeAsset the user
// themselves (403 for anyone else).
// With no sign-in, an anonymous request acts as the catalog's owner.

#pragma once
#import <ODataService/ODataService.h>
#import "LBStockProcedures.h"

NS_ASSUME_NONNULL_BEGIN

@protocol LBSaleOrderActions <ODataActions>
- (nullable SaleOrder *)confirm:(ODataReply *)reply;
- (nullable SaleOrder *)close:(ODataReply *)reply;
- (nullable SaleOrder *)cancel:(ODataReply *)reply;
- (nullable SaleOrder *)reopen:(ODataReply *)reply;
- (nullable SaleOrder *)expandKits:(ODataReply *)reply;
- (nullable Shipment *)shipWithLines:(NSDictionary *)lines from:(Location *)from day:(nullable NSDate *)day reply:(ODataReply *)reply;
- (nullable CustomerReturn *)returnWithLines:(NSDictionary *)lines
                                          at:(Location *)at
                                      reason:(NSString *)reason
                                        note:(nullable NSString *)note
                                         day:(nullable NSDate *)day
                                       reply:(ODataReply *)reply;
@end

@protocol LBPurchaseOrderActions <ODataActions>
- (nullable PurchaseOrder *)confirm:(ODataReply *)reply;
- (nullable PurchaseOrder *)close:(ODataReply *)reply;
- (nullable PurchaseOrder *)cancel:(ODataReply *)reply;
- (nullable PurchaseOrder *)reopen:(ODataReply *)reply;
- (nullable Receipt *)receiveWithLines:(NSDictionary *)lines at:(Location *)at day:(nullable NSDate *)day reply:(ODataReply *)reply;
- (nullable SupplierReturn *)returnWithLines:(NSDictionary *)lines
                                        from:(Location *)from
                                      reason:(NSString *)reason
                                        note:(nullable NSString *)note
                                         day:(nullable NSDate *)day
                                       reply:(ODataReply *)reply;
@end

@protocol LBStockItemActions <ODataActions>
- (nullable Move *)transferWithQuantity:(NSDecimalNumber *)quantity from:(Location *)from to:(Location *)to reply:(ODataReply *)reply;
- (nullable Move *)adjustWithQuantity:(NSDecimalNumber *)quantity
                                   at:(Location *)at
                               reason:(NSString *)reason
                                 note:(nullable NSString *)note
                                reply:(ODataReply *)reply;
- (nullable Assembly *)assembleWithBatches:(NSDecimalNumber *)batches
                                        at:(Location *)at
                                       day:(nullable NSDate *)day
                               disassemble:(nullable NSNumber *)disassemble
                                     reply:(ODataReply *)reply;
@end

@protocol LBWarehouseActions <ODataActions>
- (nullable StockCount *)countWithLocation:(nullable Location *)location
                                     found:(NSArray *)found
                                       day:(nullable NSDate *)day
                                     reply:(ODataReply *)reply;
- (nullable NSArray<PurchaseOrder *> *)reorderWithDay:(nullable NSDate *)day reply:(ODataReply *)reply;
@end

@protocol LBUserActions <ODataActions>
- (nullable Asset *)makeAssetWithName:(NSString *)name
                                 make:(NSString *)make
                                model:(NSString *)model
                                 kind:(nullable NSString *)kind
                                 year:(nullable NSNumber *)year
                                 fuel:(nullable NSString *)fuel
                               serial:(nullable NSString *)serial
                                  day:(nullable NSDate *)day
                                price:(nullable NSDecimalNumber *)price
                             currency:(nullable NSString *)currency
                               seller:(nullable NSString *)seller
                                meter:(nullable NSString *)meter
                              reading:(nullable NSDecimalNumber *)reading
                                reply:(ODataReply *)reply;
@end

@interface User (LBStockActions) <LBUserActions>
@end

@interface SaleOrder (LBStockActions) <LBSaleOrderActions>
@end

@interface PurchaseOrder (LBStockActions) <LBPurchaseOrderActions>
@end

@interface StockItem (LBStockActions) <LBStockItemActions>
@end

@interface Warehouse (LBStockActions) <LBWarehouseActions>
@end

NS_ASSUME_NONNULL_END
