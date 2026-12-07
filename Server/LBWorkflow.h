// Logbook's processes (Model/*.bpmn, built by wf-build into
// Logbook.wfdeployment beside the server) run by WorkflowKit's engine in
// the server, beside the logbook's store, and its API served under the
// server's (http://<host>:<Port>/workflow/: Tasks, ProcessInstances, their
// actions; WorkflowKit's WFODataService.h).
//
// Procure to receipt (Model/ProcureToReceipt.bpmn): each purchase order
// saved as a draft, from Reorder or entered, starts it once it is saved, its variable
// purchaseOrder the order's id, catalog its catalog's. Confirm the order
// is offered to the catalog's managers, Receive the goods to its keepers,
// as the logbook's permissions say who they are (-rolesAuthenticatorOver:). Its people's tasks are done with the
// entries of the model's flow Purchasing (Model/Purchasing.flow: Confirm,
// its ConfirmPurchaseOrder; Receive, its ReceiveGoods), whose screens the
// app shows in its own views: what a form saves is the logbook's, and its instance
// submitted to the task (WorkflowKit.SubmitForm) completes it, its
// elements the process's variables (orderState); its service tasks are
// here:
//
//   orderReceived   fullyReceived, whether nothing of the order is
//                   outstanding
//   closeOrder      the order closed (its Close)
//
// Order to cash (Model/OrderToCash.bpmn) is a sale's, as that is a
// purchase's: each sale order saved as a draft starts it (not a service's
// or a tyre change's sale of its parts, shipped as it is saved), its
// variable saleOrder the order's id, catalog its catalog's; Confirm the
// order the managers', Ship the goods the keepers', done with the flow
// Selling (Model/Selling.flow: Confirm, its ConfirmSaleOrder; Ship, its
// ShipGoods). Its service tasks:
//
//   orderShipped    fullyShipped, whether nothing of the order is
//                   outstanding
//   closeSaleOrder  the order closed (its Close)
//
// Count review (Model/CountReview.bpmn): each count saved as counted (a
// keeper's, CountStock) starts it, its variable stockCount the count's id,
// catalog its warehouse's catalog's; Review the count the managers', done
// with the flow Counting (Model/Counting.flow: Review, its
// ReviewStockCount): posted, the count's differences adjusted as it saves
// (lb_postChangedCounts), or rejected.
//
// Transfer stock (Model/TransferStock.bpmn): each transfer asked for (a
// keeper's, RequestTransfer) starts it, its variable stockTransfer the
// transfer's id, fromWarehouse the warehouse it goes from; Move the stock
// that warehouse's keepers' (keeperAt:<warehouse>), done with the flow
// Transferring (Model/Transferring.flow: Move, its MoveStock): moved, its
// move made as it saves (lb_moveChangedTransfers), or cancelled.
//
// Customer return and supplier return (Model/CustomerReturn.bpmn,
// SupplierReturn.bpmn): each return asked for (RequestCustomerReturn,
// RequestSupplierReturn) starts one, its variable customerReturn or
// supplierReturn the return's id, catalog its order's catalog's; Receive
// the return (Send the return) its keepers', done with the flow Selling's
// ReceiveReturn (Purchasing's SendReturn: ReceiveCustomerReturn,
// SendSupplierReturn): returned, its moves made as it saves
// (lb_returnChangedReturns), or cancelled.
//
// Maintenance order (Model/MaintenanceOrder.bpmn): each work order saved
// not yet done, a draft or planned (a service entered done has none),
// starts it, its variable service the order's id, asset its asset's. Plan
// the work is its asset's owner's (owner:<asset>), Do the work its owner's
// or whoever it is assigned to (assignee:<service>), done with the flow
// Maintenance (Model/Maintenance.flow: Plan, its PlanWorkOrder; Do, its
// DoWorkOrder): planned, or cancelled; done, or cancelled. Its service task:
//
//   closeWorkOrder  the order closed (WorkState Closed)
//
// Work order at a place (Model/PlaceWorkOrder.bpmn): each work order at a
// place saved not yet done starts it instead, its variables service and
// place. Plan the work is the place's keeper's (placeKeeper:<place>: the
// keeper of it or of what it is within), Do the work theirs or the
// assignee's, done with the flow PlaceWork (Model/PlaceWork.flow: Plan,
// its PlanPlaceWorkOrder; Do, its DoPlaceWorkOrder); closed by
// closeWorkOrder.
//
// Maintenance job (Model/MaintenanceJob.bpmn): each job saved not planned
// yet starts it, its variable job the job's id. Plan the job is whoever
// raised it's (planner:<job>), done with the flow Jobs (Model/Jobs.flow:
// Plan, its PlanJob). Its service task:
//
//   planJobOrders   its date, crew, person and type each of its draft
//                   orders', planned; then each order's Plan the work
//                   done (workState Planned)
//
// Settings: Workflow, the engine's store: a SQLite file (default
// Workflow.sqlite beside a SQLite logbook; Temporary, in memory, and with
// a temporary logbook), or a database's URL; WorkflowStoreType, its kind
// as StoreType's (SQLite, PostgreSQL, MySQL; default a URL's by its
// scheme, a file's SQLite, and the logbook's when Workflow is not given) -- with the logbook on a
// database server and Workflow not given, the processes are kept in the
// logbook's database; WorkflowSchema, the schema they are kept in on a
// database server (default workflow; in MySQL, a database of that name),
// apart from the logbook's tables; Processes, the built deployment
// (default Logbook.wfdeployment beside the server).

#pragma once
#import <ODataService/ODataServer.h>
#import <WorkflowKit/WorkflowKit.h>

@class PurchaseOrder;

NS_ASSUME_NONNULL_BEGIN

// A store type by its short name (StoreType's: SQLite, PostgreSQL, MySQL),
// its library loaded when nothing registered it: the server's.
NSString *LBStoreType(NSString *_Nullable name);

@interface LBWorkflow : NSObject

// The engine over its store, opened, the processes deployed, its service
// tasks those above, over the logbook's store; nil, and why.
- (nullable instancetype)initWithConfiguration:(HSConfiguration *)configuration
                                   coordinator:(NSPersistentStoreCoordinator *)coordinator
                                temporaryStore:(BOOL)temporary
                                         error:(NSError **)error;
@property (nonatomic, readonly, strong) WFProcessEngine *engine;
// Its API, under the server's root. With no sign-in set (the logbook tried
// out), everyone is a trial user who may work every task.
- (ODataService *)serviceAtRoot:(NSURL *)root signedIn:(BOOL)signedIn;
// Signed in, its API's authenticator: the server's, the user's roles
// added as the logbook's permissions make them -- the claims manager and
// keeper, the catalogs (ids) they manage and keep -- and the task list
// theirs to work (Tasks.Work). The processes offer each task to its
// catalog's (candidate groups manager:<catalog>, keeper:<catalog>).
- (id<HSAuthenticator>)rolesAuthenticatorOver:(id<HSAuthenticator>)authenticator;

// A purchase order saved as a draft, whoever saved it, starts procure to
// receipt once the save is done (a save refused does nothing): its id the
// variable purchaseOrder, and the business key. Its tasks are completed by
// their forms' submissions, not by the facts saved. Posted on the main
// queue each time the engine has done so.
FOUNDATION_EXPORT NSNotificationName const LBWorkflowDidSettleNotification;

@end

NS_ASSUME_NONNULL_END
