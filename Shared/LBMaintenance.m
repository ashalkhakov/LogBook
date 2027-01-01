#import "LBMaintenance.h"
#import "LBAssets.h"
#import "LBDisplay.h"
#import "LBPlanned.h"
#import "LBProcedures.h"
#import "Event+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "FunctionalLocation+CoreDataClass.h"
#import "LBPlaceLists.h"
#import "LBWorkOrderSteps.h"
#import "VehicleDriver+CoreDataClass.h"
#import "WorkRequest+CoreDataClass.h"
#import "Crew+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "LogbookValidation.h"
#import <ORMRuntime/ORMQueryInterpreter.h>

static BOOL LBIsState(Service *service, NSString *state) {
    return [service.workState isEqualToString:state];
}

@implementation Service (LBWorkOrder)

- (BOOL)lb_isOpenWorkOrder {
    return self.workState.length && !self.lb_isFinishedWorkOrder;
}

- (BOOL)lb_isFinishedWorkOrder {
    return LBIsState(self, LBWorkDone) || LBIsState(self, LBWorkClosed) || LBIsState(self, LBWorkCancelled);
}

- (NSString *)lbOrderTitle {
    if (self.title.length) return self.title;
    NSMutableArray<NSString *> *tasks = [NSMutableArray array];
    for (ServiceItem *item in self.serviceItems) {
        if (!item.isDeleted && item.task.length && ![tasks containsObject:item.task]) [tasks addObject:item.task];
    }
    [tasks sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    return tasks.count ? [tasks componentsJoinedByString:@", "] : self.lbKind;
}

- (NSString *)lbStateText {
    return self.workState.length ? self.workState : LBWorkDone;
}

- (NSString *)lbTypeText {
    return self.maintenanceType.name ?: @"";
}

- (NSString *)lbPlannedText {
    return LBDayText(self.plannedDate) ?: @"";
}

- (NSString *)lbAssigneeText {
    return self.assignee ? self.assignee.lbTitle : @"";
}

- (NSString *)lbAssetText {
    if (self.workPlace) return self.workPlace.lbPath;
    return self.vehicle.lbTitle ?: @"";
}

+ (Service *)lb_newDraftBy:(User *)user in:(NSManagedObjectContext *)context {
    Service *order = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Service class]) inManagedObjectContext:context];
    order.id = [NSUUID UUID];
    order.enteredBy = user;
    order.currency = user.lbCurrency;
    order.workState = LBWorkDraft;
    order.maintenanceType = [MaintenanceType lb_defaultInContext:context];
    return order;
}

+ (Service *)lb_newDraftOfAsset:(Asset *)asset by:(User *)user {
    Service *order = [self lb_newDraftBy:user in:asset.managedObjectContext];
    order.vehicle = (Vehicle *)asset;
    if (asset.owner) order.currency = asset.owner.lbCurrency;
    return order;
}

+ (Service *)lb_newDraftAtPlace:(FunctionalLocation *)place by:(User *)user {
    Service *order = [self lb_newDraftBy:user in:place.managedObjectContext];
    order.workPlace = place;
    return order;
}

- (NSDictionary<NSString *, NSString *> *)lb_draftGiven {
    NSMutableDictionary *given = [@{ @"workState": self.workState ?: LBWorkDraft, @"enteredBy": self.enteredBy.email ?: @"",
                                     @"currency": self.currency ?: @"" } mutableCopy];
    if (self.workPlace) given[@"workPlace"] = self.workPlace.id.UUIDString ?: @"";
    return given;
}

- (NSString *)lb_flowName {
    return self.workPlace ? @"PlaceWork" : @"Maintenance";
}

- (NSString *)lb_planFormName {
    return self.workPlace ? LBPlanPlaceWorkOrderForm : LBPlanWorkOrderForm;
}

- (NSString *)lb_doFormName {
    return self.workPlace ? LBDoPlaceWorkOrderForm : LBDoWorkOrderForm;
}

- (NSArray<User *> *)lb_assignees {
    if (self.workPlace) return self.workPlace.lbAssignees;
    Asset *asset = self.vehicle;
    NSMutableArray<User *> *users = [NSMutableArray array];
    if (asset.owner) [users addObject:asset.owner];
    NSMutableArray<User *> *drivers = [NSMutableArray array];
    for (VehicleDriver *driver in asset.vehicleDrivers) {
        if (!driver.isDeleted && driver.user && ![users containsObject:driver.user] && ![drivers containsObject:driver.user])
            [drivers addObject:driver.user];
    }
    [drivers sortUsingDescriptors:LBByTitle()];
    [users addObjectsFromArray:drivers];
    return users;
}

- (BOOL)lb_mayPlan {
    return LBIsState(self, LBWorkDraft) || LBIsState(self, LBWorkPlanned);
}

- (BOOL)lb_mayDo {
    return self.lb_isOpenWorkOrder && !LBIsState(self, LBWorkDraft);
}

- (BOOL)lb_isKeptBy:(User *)user {
    if (!user) return NO;
    for (FunctionalLocation *up = self.workPlace; up; up = up.container) if (up.keeper == user) return YES;
    return self.vehicle && self.vehicle.owner == user;
}

- (BOOL)lb_mayBePutOffBy:(User *)user {
    return self.job && self.lb_isOpenWorkOrder && ([self lb_isKeptBy:user] || (user && self.assignee == user));
}

- (Service *)lb_putOffTo:(NSDate *)day by:(User *)user error:(NSError **)error {
    NSString *why = !self.job ? @"It is in no job: plan it for another day instead."
                  : !self.lb_isOpenWorkOrder ? @"It is done with: there is nothing to put off."
                  : ![self lb_mayBePutOffBy:user] ? @"Only its owner, or whoever it is assigned to, puts it off."
                  : !day ? @"Say to which day." : nil;
    if (why) {
        LBFail(error, why);
        return nil;
    }
    Service *again = self.workPlace ? [Service lb_newDraftAtPlace:self.workPlace by:user] : [Service lb_newDraftOfAsset:self.vehicle by:user];
    again.title = self.title;
    again.maintenanceType = self.maintenanceType;
    again.note = self.note;
    again.crew = self.crew;
    again.assignee = self.assignee;
    again.plannedDate = day;
    again.raisedAgainFrom = self;
    for (ServiceItem *item in self.serviceItems) if (!item.isDeleted && item.task.length) [again lb_addTask:item.task cost:nil];
    Reminder *reminder = self.raisedFrom;
    WorkRequest *request = self.workRequest;
    self.raisedFrom = nil;
    self.workRequest = nil;
    again.raisedFrom = reminder;
    again.workRequest = request;
    self.workState = LBWorkCancelled;
    return again;
}

- (void)lb_raiseFrom:(Reminder *)reminder {
    self.raisedFrom = reminder;
    if (reminder.lbWork.length) [self lb_addTask:reminder.lbWork cost:nil];
}

- (ServiceItem *)lb_addTask:(NSString *)task cost:(NSDecimalNumber *)cost {
    ServiceItem *item = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([ServiceItem class])
                                                      inManagedObjectContext:self.managedObjectContext];
    item.id = [NSUUID UUID];
    item.service = self;
    item.task = task;
    item.costAmount = cost;
    item.costCurrency = cost ? (self.currency.length ? self.currency : (self.enteredBy.lbCurrency ?: LBDeviceCurrency())) : nil;
    return item;
}

@end

/* A task's cost, given, is in its service's currency where it has none
   yet: set with the amount, as a user types it. */
@implementation ServiceItem (LBWorkOrder)

- (void)setCostAmount:(NSDecimalNumber *)amount {
    NSString *key = @"costAmount";
    [self willChangeValueForKey:key];
    [self setPrimitiveValue:amount forKey:key];
    [self didChangeValueForKey:key];
    if (amount && !self.costCurrency && self.service.currency.length) self.costCurrency = self.service.currency;
}

@end

@implementation Schedule (LBMaintenanceRow)

- (NSString *)lbAssetText {
    return self.vehicle.lbTitle ?: @"";
}

- (NSString *)lbPlanText {
    return self.lbPlan ?: @"Own";
}

@end

@implementation Asset (LBMaintenanceRow)

- (NSString *)lbKindText {
    return self.lb_kind ?: @"";
}

- (NSString *)lbStateText {
    return self.lb_state;
}

- (NSString *)lbCriticalityText {
    return self.criticality ?: @"";
}

/* Its latest event at a distance, its reading as it was entered. */
- (NSString *)lbReadingText {
    Event *latest = nil;
    for (Record *record in self.records) {
        if (record.isDeleted || ![record isKindOfClass:[Event class]]) continue;
        Event *event = (Event *)record;
        if (!event.timestamp || !event.mileageQuantity || !event.mileageDistanceUnit) continue;
        if (!latest || [event.timestamp compare:latest.timestamp] == NSOrderedDescending) latest = event;
    }
    return latest ? LBDistanceText(latest.mileageQuantity, latest.mileageDistanceUnit) ?: @"" : @"";
}

- (NSString *)lbNextDueText {
    NSDate *now = [NSDate date];
    Reminder *first = nil;
    NSDate *firstDay = nil;
    for (Record *record in self.records) {
        if (record.isDeleted || ![record isKindOfClass:[Reminder class]]) continue;
        Reminder *reminder = (Reminder *)record;
        if (!reminder.lb_isOpen) continue;
        NSDate *day = [reminder lbDayAsOf:now estimated:NULL];
        if (!day) continue;
        if (!firstDay || [day compare:firstDay] == NSOrderedAscending) {
            first = reminder;
            firstDay = day;
        }
    }
    return first ? [NSString stringWithFormat:@"%@, due %@", first.lbWork, first.lbDue] : @"";
}

- (NSUInteger)lbOpenWorkOrderCount {
    NSUInteger open = 0;
    for (Record *record in self.records) {
        if (!record.isDeleted && [record isKindOfClass:[Service class]] && ((Service *)record).lb_isOpenWorkOrder) open++;
    }
    return open;
}

@end

@implementation LBMaintenance

/* The objects of one of the model's queries, of the class, those of the
   assets, each once. */
static NSArray *LBQueried(ORMQueryResult *result, NSError *error, NSString *name, Class cls, NSArray<Asset *> *assets) {
    if (!result) NSLog(@"Logbook: %@ not listed: %@", name, error.localizedDescription);
    NSSet *of = [NSSet setWithArray:assets];
    NSMutableArray *objects = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (id object in result.objects ?: @[]) {
        if (![object isKindOfClass:cls] || [object isDeleted] || [object isInserted] || [seen containsObject:object]) continue;
        if (![of containsObject:[object valueForKey:@"vehicle"]]) continue;
        [seen addObject:object];
        [objects addObject:object];
    }
    return objects;
}

static BOOL LBPassesFilter(Service *service, LBWorkOrderFilter filter) {
    if (LBIsState(service, LBWorkCancelled) && filter != LBWorkOrdersAll) return NO;
    BOOL open = service.lb_isOpenWorkOrder;
    return !((filter == LBWorkOrdersOpen && !open) || (filter == LBWorkOrdersDone && open));
}

+ (NSArray<Service *> *)sortedWorkOrders:(NSArray<Service *> *)orders {
    return [orders sortedArrayUsingComparator:^NSComparisonResult(Service *a, Service *b) {
        BOOL openA = a.lb_isOpenWorkOrder, openB = b.lb_isOpenWorkOrder;
        if (openA != openB) return openA ? NSOrderedAscending : NSOrderedDescending;
        if (openA) {
            if (a.plannedDate && b.plannedDate) {
                NSComparisonResult byDay = [a.plannedDate compare:b.plannedDate];
                if (byDay != NSOrderedSame) return byDay;
            } else if (a.plannedDate || b.plannedDate) {
                return a.plannedDate ? NSOrderedAscending : NSOrderedDescending;
            }
        }
        NSDate *whenA = a.timestamp ?: a.plannedDate, *whenB = b.timestamp ?: b.plannedDate;
        if (whenA && whenB && ![whenA isEqualToDate:whenB]) return [whenB compare:whenA];
        if (whenA || whenB) return whenA ? NSOrderedAscending : NSOrderedDescending;
        return [a.lbOrderTitle localizedCaseInsensitiveCompare:b.lbOrderTitle];
    }];
}

+ (NSArray<Service *> *)workOrdersOfAssets:(NSArray<Asset *> *)assets filter:(LBWorkOrderFilter)filter {
    NSManagedObjectContext *context = assets.firstObject.managedObjectContext;
    if (!context) return @[];
    NSError *error = nil;
    NSMutableArray<Service *> *orders = [NSMutableArray array];
    for (Service *service in LBQueried([LogbookQueries workOrdersInContext:context error:&error], error, @"WorkOrders", [Service class], assets)) {
        if (LBPassesFilter(service, filter)) [orders addObject:service];
    }
    return [self sortedWorkOrders:orders];
}

+ (NSArray<Service *> *)workOrdersAtPlaces:(NSArray<FunctionalLocation *> *)places inContext:(NSManagedObjectContext *)context
                                    filter:(LBWorkOrderFilter)filter {
    if (!context) return @[];
    NSError *error = nil;
    ORMQueryResult *result = [LogbookQueries placeWorkInContext:context error:&error];
    if (!result) NSLog(@"Logbook: PlaceWork not listed: %@", error.localizedDescription);
    NSSet *at = places ? [NSSet setWithArray:places] : nil;
    NSMutableOrderedSet<Service *> *orders = [NSMutableOrderedSet orderedSet];
    for (id object in result.objects ?: @[]) {
        if (![object isKindOfClass:[Service class]] || [object isDeleted] || [object isInserted]) continue;
        Service *service = object;
        if (at && ![at containsObject:service.workPlace]) continue;
        if (LBPassesFilter(service, filter)) [orders addObject:service];
    }
    return [self sortedWorkOrders:orders.array];
}

+ (NSArray<Schedule *> *)schedulesOfAssets:(NSArray<Asset *> *)assets {
    NSManagedObjectContext *context = assets.firstObject.managedObjectContext;
    if (!context) return @[];
    NSError *error = nil;
    NSMutableArray<Schedule *> *schedules = [LBQueried([LogbookQueries preventiveMaintenanceInContext:context error:&error], error,
                                                       @"PreventiveMaintenance", [Schedule class], assets) mutableCopy];
    NSDate *now = [NSDate date];
    NSMapTable<Schedule *, NSDate *> *due = [NSMapTable strongToStrongObjectsMapTable];
    for (Schedule *schedule in schedules) {
        NSDate *day = [schedule.lb_openReminder lbDayAsOf:now estimated:NULL];
        if (day) [due setObject:day forKey:schedule];
    }
    [schedules sortUsingComparator:^NSComparisonResult(Schedule *a, Schedule *b) {
        NSDate *dayA = [due objectForKey:a], *dayB = [due objectForKey:b];
        if (dayA && dayB && ![dayA isEqualToDate:dayB]) return [dayA compare:dayB];
        if ((dayA != nil) != (dayB != nil)) return dayA ? NSOrderedAscending : NSOrderedDescending;
        NSComparisonResult byAsset = [a.lbAssetText localizedCaseInsensitiveCompare:b.lbAssetText];
        if (byAsset != NSOrderedSame) return byAsset;
        return [a.lbWork localizedCaseInsensitiveCompare:b.lbWork];
    }];
    return schedules;
}

@end
