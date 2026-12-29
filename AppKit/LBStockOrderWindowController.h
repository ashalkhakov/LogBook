// An order's window (StockSale.xib, StockPurchase.xib; docs/STOCK.md,
// Orders): a sale or a purchase, its lines, its shipments or receipts and
// its returns. A purchase's window is a view of the model's form
// EditPurchaseOrder (its supplier, day, reference, note and lines, their
// items of its catalog, as the form offers them), saved by the form; its
// steps are sheets, each a view of its form: Confirm or Cancel,
// ConfirmPurchaseOrder; Receive, ReceiveGoods (a receipt made of what is
// outstanding, each line's quantity changed or taken away), submitted to
// the order's process. A sale's is the order's own, its steps the server's
// actions; Close and Reopen, and returns, are.

#import "LBStockEditor.h"

@class Location, StockItem, LBTask, LBTasks, LBFormValues, LBPendingSubmission, ORMFlowSession;

NS_ASSUME_NONNULL_BEGIN

@interface LBStockOrderWindowController : LBStockEditor

// The window of a SaleOrder or a PurchaseOrder.
- (instancetype)initWithStore:(LBStore *)store order:(NSManagedObject *)order;
// A return asked for (a CustomerReturn, a SupplierReturn), in its order's
// window: its Receive (Send) the return task's (LBStockEditor's task), its
// sheet shown as the window is.
- (instancetype)initWithStore:(LBStore *)store returning:(NSManagedObject *)back;
@property (nonatomic, readonly, strong, nullable) NSManagedObject *returning;
@property (nonatomic, readonly, strong) NSManagedObject *order;
// A sale (else a purchase).
@property (nonatomic, readonly) BOOL sale;

// Its lines, by item, a phantom kit's components under its line; its
// shipments or receipts, the latest first.
@property (nonatomic, readonly, copy) NSArray *lines;
@property (nonatomic, readonly, copy) NSArray *documents;
// Its returns, the latest first.
@property (nonatomic, readonly, copy) NSArray *returns;
@property (nonatomic, strong) IBOutlet NSArrayController *lineList;
// An order's forms, as its window and its sheets bind them
// (LBFormValues.h): EditPurchaseOrder (EditSaleOrder), always;
// ConfirmPurchaseOrder (ConfirmSaleOrder), ReceiveGoods and ShipGoods while
// their sheet is shown.
@property (nonatomic, readonly, strong, nullable) LBFormValues *orderForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *confirmForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *receiveForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *shipForm;
@property (nonatomic, strong) IBOutlet NSWindow *confirmPanel;
@property (nonatomic, strong) IBOutlet NSWindow *receivePanel;
@property (nonatomic, strong) IBOutlet NSWindow *shipPanel;
// A return's forms, as their sheets bind them: RequestCustomerReturn
// (RequestSupplierReturn) while Return Line's sheet is shown,
// ReceiveCustomerReturn (SendSupplierReturn) while its task's is.
@property (nonatomic, readonly, strong, nullable) LBFormValues *returnAskForm;
@property (nonatomic, readonly, strong, nullable) LBFormValues *returnDoForm;
@property (nonatomic, strong) IBOutlet NSWindow *returnAskPanel;
@property (nonatomic, strong) IBOutlet NSWindow *returnDoPanel;
@property (nonatomic, strong) IBOutlet NSTableView *linesTable;
// What its form chooses from: the catalog's customers (suppliers), items,
// locations.
@property (nonatomic, readonly, copy) NSArray *parties;
@property (nonatomic, readonly, copy) NSArray<StockItem *> *catalogItems;
// The items its form offers a line; the picker of them (LBPicker.h) while
// its sheet is shown: Add Line's, several at once, a line of one each; and
// the line's Item's …, another item for the line chosen.
@property (nonatomic, strong) IBOutlet NSArrayController *lineItemChoices;
@property (nonatomic, readonly, strong, nullable) LBPicker *itemPicker;
- (IBAction)chooseLineItem:(nullable id)sender;
@property (nonatomic, readonly, copy) NSArray<Location *> *locations;
// What a line is about to ship or receive: how many, from or at where.
@property (nonatomic, copy, nullable) NSString *moveQuantity;
@property (nonatomic, strong, nullable) Location *moveAt;
// Why a line comes back (goes back): one of returnReasons.
@property (nonatomic, readonly, copy) NSArray<NSString *> *returnReasons;
@property (nonatomic, copy) NSString *returnReason;

// A task done with a flow's entry (ormkit:flow:Purchasing.flow#Confirm,
// LBStockEditor's task) opens its step's sheet as the window is shown.
// An order's way through its forms (Model/Purchasing.flow, Selling.flow,
// ORMRuntime's ORMFlowSession): the order's window its EditPurchaseOrder
// (EditSaleOrder); its Confirm, Cancel and Receive (Ship) buttons the
// flow's triggers, each sheet the screen they lead to, its Submit and
// Cancel the ways back.
@property (nonatomic, readonly, strong, nullable) ORMFlowSession *flow;

// A purchase's step sheet's Submit: its form saved, then submitted to
// the order's task of it; its Cancel (and Escape): nothing of it kept.
- (IBAction)submitConfirm:(nullable id)sender;
- (IBAction)submitReceive:(nullable id)sender;
- (IBAction)submitShip:(nullable id)sender;
// Return Line: a return asked for of the line chosen, so many
// (moveQuantity), for returnReason, in its sheet; its Submit saves it,
// requested (nothing moved yet: a keeper receives it, or sends it back,
// Model/CustomerReturn.bpmn, SupplierReturn.bpmn). The return's task's
// sheet's Submit: its form saved (returned, its moves made; or
// cancelled), submitted to the task.
- (IBAction)returnLine:(nullable id)sender;
- (IBAction)submitReturnAsk:(nullable id)sender;
- (IBAction)submitReturnDone:(nullable id)sender;
- (IBAction)dismissForm:(nullable id)sender;
// A purchase's Receive: its sheet, a move of each line outstanding.
- (IBAction)receiveGoods:(nullable id)sender;
// Confirm and Cancel: a purchase's sheet, its state chosen; a sale's, the
// server's. Close and Reopen, the server's.
- (IBAction)confirmOrder:(nullable id)sender;
- (IBAction)closeOrder:(nullable id)sender;
- (IBAction)cancelOrder:(nullable id)sender;
- (IBAction)reopenOrder:(nullable id)sender;
// A line of the first item, at its price (its cost), one of it; the
// chosen ones removed (a sale's through its procedure; a purchase's
// refused once some is received).
- (IBAction)addLine:(nullable id)sender;
- (IBAction)removeLine:(nullable id)sender;
// The chosen line, so many as typed, shipped from (received at) moveAt;
// every line's outstanding (shipping: what moveAt holds of each).
- (IBAction)moveLine:(nullable id)sender;
- (IBAction)moveOutstanding:(nullable id)sender;
// The chosen line, so many as typed, returned to (from) moveAt, for
// returnReason: the server's Return.
- (IBAction)returnLine:(nullable id)sender;

@end

NS_ASSUME_NONNULL_END
