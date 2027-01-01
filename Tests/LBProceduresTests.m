// The procedures (Shared/LBProcedures.h) checked over a store of the
// model's own: a SQLite file of the generated Core Data model, the model's
// tables registered, each change saved as the server saves one (automatic
// completion, then -lb_prepareForSave:, then save:). An
// XCTest suite (Tests/LBTestCase.h): each part a test, over stores of its
// own.
//
// - names: a name-based id is Python's uuid.uuid5 in Logbook's namespace;
// - determinism: two stores of the same objects, the same procedures run
//   on each, make the same objects, of the same ids;
// - a schedule started from now and the vehicle's latest distance, from the
//   last time its work was done, from what the owner says; an interval in
//   miles from a distance in kilometres;
// - closing by an event and by hand: done at its moment and distance, the
//   next due from them (ReminderNextDue agrees);
// - automatic completion: a service of the task closes the open reminder;
//   one of another vehicle, of another task, or from before the day the
//   reminder was set does not; an expense of the kind does; the earliest
//   event wins, whatever the order events are added in; an event changed
//   to no longer do the work reopens what it closed, one moved takes its
//   reminder's moment with it;
// - moved, cancelled and replaced; a record discarded: what it closed
//   reopened and the untouched next deleted, a touched one refused until
//   the owner says to keep it or delete it.

#import <Foundation/Foundation.h>
#import <CoreData/CoreData.h>
#import "LBTestCase.h"
#import "LogbookValidation.h"
#import "LBProcedures.h"
#import "LBPlanned.h"
#import "Vehicle+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "Expense+CoreDataClass.h"
#import "MeterReading+CoreDataClass.h"
#import "CostKind+CoreDataClass.h"
#import "FillUp+CoreDataClass.h"
#import "VolumeUnit+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "Catalog+CoreDataClass.h"
#import "Category+CoreDataClass.h"
#import "Trip+CoreDataClass.h"
#import "ComponentChange+CoreDataClass.h"
#import "LBStockProcedures.h"
#import "LBAssets.h"
#import "LBVehicleSummary.h"
#import "Asset+CoreDataClass.h"
#import "VehicleDriver+CoreDataClass.h"
#import "Job+CoreDataClass.h"
#import "LBJobLists.h"
#import "LBMaintenance.h"
#import "LBAssetDetails.h"
#import "LBDueTogether.h"
#import "LBOrdersChange.h"
#import "LBWorkRequests.h"
#import "PlanTask+CoreDataClass.h"
#import "Failure+CoreDataClass.h"
#import "WorkRequest+CoreDataClass.h"
#import "Document+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "Option+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import "Answer+CoreDataClass.h"
#import "ExpenseKind+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "Downtime+CoreDataClass.h"
#import "Labour+CoreDataClass.h"
#import "User+CoreDataClass.h"
#import "VehicleKind+CoreDataClass.h"
#import "EquipmentClass+CoreDataClass.h"
#import "ClassAttributeUnit+CoreDataClass.h"
#import "AssetRating+CoreDataClass.h"
#import "Checklist+CoreDataClass.h"
#import "Rescheduling+CoreDataClass.h"
#import "Reminder+CoreDataClass.h"
#import "LBIndicators.h"

#pragma mark A store

/* A context over a new SQLite store, its reference data seeded. */
static NSManagedObjectContext *LBNewStore(void) {
    NSString *path = [NSTemporaryDirectory() stringByAppendingPathComponent:
                                                 [NSString stringWithFormat:@"lb-procedures-%@.sqlite", [NSProcessInfo processInfo].globallyUniqueString]];
    NSPersistentStoreCoordinator *coordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:[LBTestCase model]];
    NSError *error = nil;
    if (![coordinator addPersistentStoreWithType:NSSQLiteStoreType configuration:nil URL:[NSURL fileURLWithPath:path] options:nil
                                           error:&error]) {
        [NSException raise:NSInternalInconsistencyException format:@"no store at %@: %@", path, error.localizedDescription];
    }
    NSManagedObjectContext *context = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    context.persistentStoreCoordinator = coordinator;
    if (![LogbookReferenceData seedContext:context error:&error] || ![context save:&error]) {
        [NSException raise:NSInternalInconsistencyException format:@"not seeded: %@", error.localizedDescription];
    }
    return context;
}

/* A save's failure, each violation said. */
static NSString *LBSaid(NSError *error) {
    NSArray *each = error.userInfo[NSDetailedErrorsKey];
    if (!each.count) return error.localizedDescription;
    NSMutableArray *said = [NSMutableArray array];
    for (NSError *e in each) [said addObject:e.localizedDescription];
    return [said componentsJoinedByString:@"; "];
}

/* Saved as the server saves: automatic completion, the model's rules. */
static BOOL LBSave(NSManagedObjectContext *context, NSString *what) {
    NSError *error = nil;
    BOOL saved = [context lb_completeRemindersOfChangedEvents:&error] && [context lb_prepareForSave:&error] && [context save:&error];
    if (!saved) {
        LBCheck([what stringByAppendingString:@" saved"], NO, LBSaid(error));
        [context rollback];
    }
    return saved;
}

#pragma mark Objects

static id LBInsert(Class cls, NSManagedObjectContext *context) {
    return [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass(cls) inManagedObjectContext:context];
}

static NSUUID *LBID(unsigned n) {
    return [[NSUUID alloc] initWithUUIDString:[NSString stringWithFormat:@"00000000-0000-0000-0000-%012x", n]];
}

static id LBFetchID(Class cls, NSUUID *uuid, NSManagedObjectContext *context) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", NSStringFromSelector(@selector(id)), uuid];
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

static id LBFetchKey(Class cls, NSString *key, id value, NSManagedObjectContext *context) {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(cls)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K == %@", key, value];
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

static DistanceUnit *LBUnit(NSString *code, NSManagedObjectContext *context) {
    return LBFetchKey([DistanceUnit class], NSStringFromSelector(@selector(code)), code, context);
}

static NSDate *LBMoment(NSString *text) {
    NSDateFormatter *iso = [[NSDateFormatter alloc] init];
    iso.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    iso.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    iso.dateFormat = text.length > 10 ? @"yyyy-MM-dd HH:mm" : @"yyyy-MM-dd";
    return [iso dateFromString:text];
}

static NSString *LBText(NSDate *date) {
    if (!date) return @"(none)";
    NSDateFormatter *iso = [[NSDateFormatter alloc] init];
    iso.locale = [[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"];
    iso.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    iso.dateFormat = @"yyyy-MM-dd HH:mm";
    return [iso stringFromDate:date];
}

static NSDecimalNumber *LBNumber(NSString *text) {
    return [NSDecimalNumber decimalNumberWithString:text];
}

static BOOL LBIs(NSDecimalNumber *number, NSString *text) {
    return number && [number compare:LBNumber(text)] == NSOrderedSame;
}

/* Anna, her Golf (id 1, or the one given), the kinds of cost a service and
   an expense are of. */
@interface LBWorld : NSObject
@property (nonatomic, strong) NSManagedObjectContext *context;
@property (nonatomic, strong) User *anna;
@property (nonatomic, strong) Vehicle *golf;
@property (nonatomic, strong) DistanceUnit *km;
@property (nonatomic, strong) DistanceUnit *mi;
@property (nonatomic, strong) CostKind *maintenance;
@property (nonatomic, strong) ExpenseKind *parking;
@end

@implementation LBWorld
@end

static Vehicle *LBVehicle(LBWorld *world, unsigned n, NSString *name) {
    Vehicle *vehicle = LBMakeAsset([Vehicle class], world.anna, @"Volkswagen", @"Golf VII", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    vehicle.id = LBID(n);
    vehicle.vehicleName = name;
    vehicle.manufactureYear = 2016;
    vehicle.fuel = @"Petrol";
    return vehicle;
}

static LBWorld *LBNewWorld(void) {
    LBWorld *world = [[LBWorld alloc] init];
    world.context = LBNewStore();
    world.anna = LBInsert([User class], world.context);
    world.anna.email = @"anna@example.org";
    world.km = LBUnit(@"km", world.context);
    world.mi = LBUnit(@"mi", world.context);
    /* The model's, seeded as every store's are. */
    world.maintenance = LBFetchKey([CostKind class], NSStringFromSelector(@selector(name)), @"Maintenance", world.context);
    world.parking = LBInsert([ExpenseKind class], world.context);
    world.parking.name = @"Parking";
    world.golf = LBVehicle(world, 1, @"Golf");
    LBSave(world.context, @"the world");
    return world;
}

static void LBEvent(LBWorld *world, Event *event, Vehicle *vehicle, unsigned n, NSString *moment) {
    event.id = LBID(n);
    event.vehicle = vehicle ?: world.golf;
    event.enteredBy = world.anna;
    event.driver = world.anna;
    event.timestamp = LBMoment(moment);
}

/* A service at a moment and a distance, an item of each task. */
static Service *LBService(LBWorld *world, Vehicle *vehicle, unsigned n, NSString *moment, NSString *km, NSArray<NSString *> *tasks) {
    Service *service = LBInsert([Service class], world.context);
    LBEvent(world, service, vehicle, n, moment);
    service.mileageQuantity = LBNumber(km);
    service.mileageDistanceUnit = world.km;
    service.garage = @"Garage Müller";
    service.maintenanceType = [MaintenanceType lb_named:LBPreventivePredetermined inContext:world.context];
    service.workState = LBWorkDone;
    service.currency = @"EUR";
    unsigned i = 0;
    for (NSString *task in tasks) {
        ServiceItem *item = LBInsert([ServiceItem class], world.context);
        item.id = LBID(n * 100 + ++i);
        item.task = task;
        item.costAmount = LBNumber(@"50");
        item.costCurrency = @"EUR";
        item.service = service;
    }
    return service;
}

static Expense *LBExpense(LBWorld *world, unsigned n, NSString *moment) {
    Expense *expense = LBInsert([Expense class], world.context);
    LBEvent(world, expense, nil, n, moment);
    expense.expenseKind = world.parking;
    expense.totalAmount = LBNumber(@"120");
    expense.totalCurrency = @"EUR";
    return expense;
}

static MeterReading *LBReading(LBWorld *world, unsigned n, NSString *moment, NSString *km) {
    MeterReading *reading = LBInsert([MeterReading class], world.context);
    LBEvent(world, reading, nil, n, moment);
    reading.mileageQuantity = LBNumber(km);
    reading.mileageDistanceUnit = world.km;
    return reading;
}

/* The oil every 15,000 km or 12 months, its id n. */
static Schedule *LBOilSchedule(LBWorld *world, unsigned n) {
    Schedule *schedule = LBInsert([Schedule class], world.context);
    schedule.id = LBID(n);
    schedule.vehicle = world.golf;
    schedule.enteredBy = world.anna;
    schedule.task = @"Oil change";
    schedule.intervalQuantity = LBNumber(@"15000");
    schedule.intervalDistanceUnit = world.km;
    schedule.duration = 12;
    return schedule;
}

static NSString *LBDue(Reminder *reminder) {
    return [NSString stringWithFormat:@"%@ %@ %@", LBText(reminder.dueDate), reminder.dueMileageQuantity ?: @"-",
                                      reminder.dueMileageDistanceUnit.code ?: @""];
}

static Reminder *LBReminder(NSUUID *uuid, LBWorld *world) {
    return LBFetchID([Reminder class], uuid, world.context);
}

static NSString *LBIDText(NSUUID *uuid) {
    return uuid.UUIDString.lowercaseString;
}

#pragma mark The checks

static void LBNames(void) {
    LBCheck(@"a name's id is uuid5 in Logbook's namespace",
            [LBNamedUUID(@"next of 00000000-0000-0000-0000-000000000001")
                isEqual:[[NSUUID alloc] initWithUUIDString:@"6b3d51c2-5387-5dc3-858e-ee27a8f00a28"]],
            LBNamedUUID(@"next of 00000000-0000-0000-0000-000000000001"));
    LBCheck(@"a day is the model's, in UTC", [LBDay(LBMoment(@"2026-06-01 23:30")) isEqualToDate:LBMoment(@"2026-06-01")], nil);
    LBCheck(@"months on: the last day of a shorter month",
            [LBAddMonths(LBMoment(@"2026-01-31"), 1) isEqualToDate:LBMoment(@"2026-02-28")], LBText(LBAddMonths(LBMoment(@"2026-01-31"), 1)));
}

/* The same procedures on two stores of the same objects: the same ids. */
static NSArray *LBRunAll(LBWorld *world) {
    NSMutableArray *made = [NSMutableArray array];
    Schedule *oil = LBOilSchedule(world, 10);
    LBReading(world, 20, @"2026-06-01 09:00", @"148000");
    LBSave(world.context, @"the schedule");
    NSDate *now = LBMoment(@"2026-06-02 10:00");
    Reminder *first = [oil lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:NULL];
    LBSave(world.context, @"started");
    [made addObject:first.id ?: [NSNull null]];
    Service *service = LBService(world, nil, 30, @"2027-05-20 11:00", @"162400", @[ @"Oil change" ]);
    LBSave(world.context, @"the service");
    Reminder *next = first.lb_nextReminder;
    [made addObject:next.id ?: [NSNull null]];
    Rescheduling *moved = [next lb_rescheduleToDate:LBMoment(@"2028-07-01") mileage:nil unit:nil note:@"away" by:world.anna
                                                 at:LBMoment(@"2027-06-01 08:00") error:NULL];
    [made addObject:moved.id ?: [NSNull null]];
    Reminder *replacement = nil;
    [next lb_cancelOn:nil replacementDueDate:LBMoment(@"2028-08-01") mileage:nil unit:nil by:world.anna at:LBMoment(@"2027-06-02 08:00")
          replacement:&replacement error:NULL];
    [made addObject:replacement.id ?: [NSNull null]];
    LBSave(world.context, @"moved and cancelled");
    [made addObject:service.id];
    return made;
}

static void LBDeterminism(void) {
    NSArray *one = LBRunAll(LBNewWorld()), *other = LBRunAll(LBNewWorld());
    LBCheck(@"two stores, the same procedures: the same ids", [one isEqualToArray:other] && ![one containsObject:[NSNull null]],
            [NSString stringWithFormat:@"%@ / %@", one, other]);
    NSString *schedule = LBIDText(LBID(10));
    NSUUID *first = LBNamedUUID([@"start of " stringByAppendingString:schedule]);
    NSUUID *next = LBNamedUUID([@"next of " stringByAppendingString:LBIDText(first)]);
    NSArray *named = @[ first, next, LBNamedUUID([LBIDText(next) stringByAppendingString:@" rescheduled 1"]),
                        LBNamedUUID([@"replacement of " stringByAppendingString:LBIDText(next)]) ];
    LBCheck(@"each named by what it is made of", [[one subarrayWithRange:NSMakeRange(0, 4)] isEqualToArray:named], one);
}

static void LBStart(void) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBReading(world, 20, @"2026-09-01 09:00", @"150000");
    LBSave(world.context, @"a schedule");
    NSDate *now = LBMoment(@"2026-10-20 18:00");
    NSError *error = nil;
    Reminder *first = [oil lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:&error];
    LBCheck(@"started from now: due in 12 months, the latest distance plus 15000 km",
            [first.dueDate isEqualToDate:LBMoment(@"2027-10-20")] && LBIs(first.dueMileageQuantity, @"165000")
                && first.dueMileageDistanceUnit == world.km && [first.setAt isEqualToDate:now] && first.schedule == oil
                && first.vehicle == world.golf && first.enteredBy == world.anna,
            error ?: LBDue(first));
    LBCheck(@"counted from today and the latest distance", [first.countedFromDate isEqualToDate:LBMoment(@"2026-10-20")]
                && LBIs(first.countedFromMileageQuantity, @"150000") && first.countedFromMileageDistanceUnit == world.km,
            LBText(first.countedFromDate));
    LBCheck(@"saved", LBSave(world.context, @"the first reminder"), nil);
    LBCheck(@"the schedule's open reminder", oil.lb_openReminder == first, nil);
    LBCheck(@"started again is refused", ![oil lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:&error]
                && error.code == LBProceduresErrorRefused, error);

    /* From the last time the work was done. */
    LBService(world, nil, 30, @"2026-06-01 10:00", @"148000", @[ @"Oil change", @"Air filter" ]);
    LBSave(world.context, @"an oil change before");
    Schedule *again = LBOilSchedule(world, 11);
    LBSave(world.context, @"another schedule");
    Reminder *counted = [again lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:&error];
    LBCheck(@"from the last oil change: 2027-06-01, 163000 km, counted from it",
            [counted.dueDate isEqualToDate:LBMoment(@"2027-06-01")] && LBIs(counted.dueMileageQuantity, @"163000")
                && [counted.countedFromDate isEqualToDate:LBMoment(@"2026-06-01")] && LBIs(counted.countedFromMileageQuantity, @"148000"),
            error ?: LBDue(counted));
    [world.context rollback];

    /* From what the owner says, an interval in miles. */
    Schedule *miles = LBOilSchedule(world, 12);
    miles.intervalQuantity = LBNumber(@"10000");
    miles.intervalDistanceUnit = world.mi;
    miles.duration = 6;
    LBSave(world.context, @"a schedule in miles");
    Reminder *said = [miles lb_startFrom:LBMoment(@"2026-03-15 08:00") mileage:LBNumber(@"140000") unit:world.km by:world.anna at:now
                                   error:&error];
    LBCheck(@"from what the owner says, 10000 mi in km",
            [said.dueDate isEqualToDate:LBMoment(@"2026-09-15")] && LBIs(said.dueMileageQuantity, @"156093.44")
                && said.dueMileageDistanceUnit == world.km,
            error ?: LBDue(said));
    LBCheck(@"saved", LBSave(world.context, @"the reminder in miles"), nil);
}

static void LBComplete(void) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    Reminder *first = [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-06-02 10:00") error:NULL];
    Service *service = LBService(world, nil, 30, @"2027-05-20 11:00", @"162400", @[ @"Brakes" ]);
    LBSave(world.context, @"a service of the brakes");
    LBCheck(@"a service of another task closes nothing", first.lb_isOpen, nil);
    NSError *error = nil;
    Reminder *next = nil;
    LBCheck(@"nor is it let", ![first lb_completeByEvent:service next:&next error:&error], error);
    LBCheck(@"nor with no event", ![first lb_completeByEvent:nil next:&next error:&error], error);
    ServiceItem *item = LBInsert([ServiceItem class], world.context);
    item.id = LBID(3099);
    item.task = @"Oil change";
    item.costAmount = LBNumber(@"40");
    item.costCurrency = @"EUR";
    item.service = service;
    LBSave(world.context, @"the oil change added to it");
    next = first.lb_nextReminder;
    LBCheck(@"an item of the task added: closed by it, at its moment and distance",
            first.event == service && [first.doneAt isEqualToDate:service.timestamp] && LBIs(first.doneMileageQuantity, @"162400")
                && first.doneMileageDistanceUnit == world.km,
            LBText(first.doneAt));
    LBCheck(@"the next made: due 12 months and 15000 km on, set at the moment done",
            next && [next.dueDate isEqualToDate:LBMoment(@"2028-05-20")] && LBIs(next.dueMileageQuantity, @"177400")
                && [next.setAt isEqualToDate:service.timestamp] && next.schedule == oil && next.vehicle == world.golf && next.lb_isOpen,
            LBDue(next));
    LBCheck(@"counted from the service: its day and distance", [next.countedFromDate isEqualToDate:LBMoment(@"2027-05-20")]
                && LBIs(next.countedFromMileageQuantity, @"162400") && next.countedFromMileageDistanceUnit == world.km,
            LBText(next.countedFromDate));
    LBCheck(@"untouched", !next.lb_isTouched, nil);
    ORMQueryResult *nextDue = [LogbookQueries reminderNextDueInContext:world.context error:&error];
    NSDate *said = nil;
    for (NSArray *row in nextDue.rows) {
        if ([row[0] isEqual:first.id]) said = row[2];
    }
    LBCheck(@"ReminderNextDue says the same day", [said isEqual:next.dueDate], error ?: LBText(said));

    /* Closed by the event chosen: a one-off set before it, which saving the
       reminder alone closes nothing of. */
    Reminder *brakes = LBInsert([Reminder class], world.context);
    brakes.id = LBID(50);
    brakes.vehicle = world.golf;
    brakes.enteredBy = world.anna;
    brakes.task = @"Brakes";
    brakes.dueDate = LBMoment(@"2027-06-01");
    brakes.setAt = LBMoment(@"2027-05-01 09:00");
    LBSave(world.context, @"a one-off for the brakes");
    LBCheck(@"saved open", brakes.lb_isOpen, nil);
    LBCheck(@"closed by the service chosen", [brakes lb_completeByEvent:service next:&next error:&error] && brakes.event == service && !next,
            error);
    LBCheck(@"saved", LBSave(world.context, @"closed by it"), nil);
    LBCheck(@"closed again is refused", ![brakes lb_completeByEvent:service next:NULL error:&error], nil);
}

/* A schedule that recurs after a distance, closed by an event at none:
   closed, and no next made; one by months alone makes its next. */
static void LBNoMileage(void) {
    LBWorld *world = LBNewWorld();
    Schedule *permit = LBInsert([Schedule class], world.context);
    permit.id = LBID(10);
    permit.vehicle = world.golf;
    permit.enteredBy = world.anna;
    permit.expenseKind = world.parking;
    permit.intervalQuantity = LBNumber(@"10000");
    permit.intervalDistanceUnit = world.km;
    permit.duration = 12;
    LBSave(world.context, @"a schedule by distance and months");
    Reminder *first = [permit lb_startFrom:LBMoment(@"2026-01-01 09:00") mileage:LBNumber(@"140000") unit:world.km by:world.anna
                                        at:LBMoment(@"2026-10-20 18:00") error:NULL];
    LBSave(world.context, @"started");
    Expense *paid = LBExpense(world, 30, @"2026-12-01 09:00");
    LBSave(world.context, @"an expense at no distance");
    LBCheck(@"closed by it, and no next made", first.event == paid && !first.lb_nextReminder && !permit.lb_openReminder, LBDue(first));
    permit.intervalQuantity = nil;
    permit.intervalDistanceUnit = nil;
    paid.timestamp = LBMoment(@"2026-12-02 09:00");
    LBSave(world.context, @"by months alone, the expense moved a day");
    Reminder *next = first.lb_nextReminder;
    LBCheck(@"by months alone: its next, due on a day only", next && [next.dueDate isEqualToDate:LBMoment(@"2027-12-02")]
                && !next.dueMileageQuantity, LBDue(next));
}

static void LBAutomatic(void) {
    LBWorld *world = LBNewWorld();
    Vehicle *other = LBVehicle(world, 2, @"Polo");
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    Reminder *first = [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-10-20 18:00") error:NULL];
    LBSave(world.context, @"started");
    LBService(world, other, 30, @"2026-11-01 10:00", @"60000", @[ @"Oil change" ]);
    LBSave(world.context, @"another vehicle's oil change");
    LBCheck(@"another vehicle's closes nothing", first.lb_isOpen, nil);
    LBService(world, nil, 31, @"2026-10-19 10:00", @"152000", @[ @"Oil change" ]);
    LBSave(world.context, @"one the day before it was set");
    LBCheck(@"nor one from before the day it was set", first.lb_isOpen, nil);
    Service *sameDay = LBService(world, nil, 32, @"2026-10-20 08:00", @"152100", @[ @"Oil change" ]);
    LBSave(world.context, @"one the day it was set");
    LBCheck(@"one the day it was set closes it", first.event == sameDay, nil);

    /* A one-off of a kind of expense. */
    Reminder *permit = LBInsert([Reminder class], world.context);
    permit.id = LBID(40);
    permit.vehicle = world.golf;
    permit.enteredBy = world.anna;
    permit.expenseKind = world.parking;
    permit.dueDate = LBMoment(@"2026-12-31");
    permit.setAt = LBMoment(@"2026-10-20 18:00");
    LBSave(world.context, @"a one-off");
    Expense *paid = LBExpense(world, 41, @"2026-12-01 09:00");
    LBSave(world.context, @"an expense of its kind");
    LBCheck(@"an expense of the kind closes it, at no distance", permit.event == paid && !permit.doneMileageQuantity
                && !permit.lb_nextReminder, nil);

    /* Changed so that it no longer does the work: reopened, its next gone. */
    Reminder *next = first.lb_nextReminder;
    NSUUID *nextID = next.id;
    for (ServiceItem *item in [sameDay.serviceItems copy]) [world.context deleteObject:item];
    ServiceItem *wash = LBInsert([ServiceItem class], world.context);
    wash.id = LBID(3299);
    wash.task = @"Wash";
    wash.costAmount = LBNumber(@"10");
    wash.costCurrency = @"EUR";
    wash.service = sameDay;
    LBSave(world.context, @"the oil change taken off the service");
    LBCheck(@"the item taken off: reopened, the next deleted", first.lb_isOpen && !first.event && !LBReminder(nextID, world), nil);

    /* Moved: the reminder's moment follows it. */
    Service *later = LBService(world, nil, 34, @"2026-11-10 10:00", @"153000", @[ @"Oil change" ]);
    LBSave(world.context, @"another oil change");
    LBCheck(@"closed by it", first.event == later, nil);
    later.timestamp = LBMoment(@"2026-11-12 10:00");
    later.mileageQuantity = LBNumber(@"153500");
    LBSave(world.context, @"moved two days");
    next = first.lb_nextReminder;
    LBCheck(@"its moment and distance follow, and the untouched next", [first.doneAt isEqualToDate:later.timestamp]
                && LBIs(first.doneMileageQuantity, @"153500") && [next.dueDate isEqualToDate:LBMoment(@"2027-11-12")]
                && LBIs(next.dueMileageQuantity, @"168500") && [next.setAt isEqualToDate:later.timestamp],
            LBDue(next));
}

/* The earliest event wins: two oil changes added in either order leave the
   same reminders. */
static NSArray *LBTwoOilChanges(BOOL laterFirst) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna at:LBMoment(@"2026-10-20 18:00")
                error:NULL];
    LBSave(world.context, @"started");
    NSArray *order = laterFirst ? @[ @1, @0 ] : @[ @0, @1 ];
    for (NSNumber *which in order) {
        if (which.intValue == 0) LBService(world, nil, 30, @"2026-11-01 10:00", @"152000", @[ @"Oil change" ]);
        else LBService(world, nil, 31, @"2027-03-01 10:00", @"158000", @[ @"Oil change" ]);
        LBSave(world.context, @"an oil change");
    }
    NSMutableArray *said = [NSMutableArray array];
    NSArray *reminders = [oil.reminders.allObjects sortedArrayUsingDescriptors:@[ [NSSortDescriptor
                                                                                     sortDescriptorWithKey:NSStringFromSelector(@selector(setAt))
                                                                                                 ascending:YES] ]];
    for (Reminder *reminder in reminders) {
        [said addObject:[NSString stringWithFormat:@"%@ set %@ due %@ done %@ by %@", LBIDText(reminder.id), LBText(reminder.setAt),
                                                   LBDue(reminder), LBText(reminder.doneAt), LBIDText(reminder.event.id) ?: @"-"]];
    }
    return said;
}

static void LBEarliestWins(void) {
    NSArray *inOrder = LBTwoOilChanges(NO), *laterFirst = LBTwoOilChanges(YES);
    LBCheck(@"two oil changes: the first closes the reminder, the second its next", inOrder.count == 3
                && [inOrder[0] hasSuffix:LBIDText(LBID(30))] && [inOrder[1] hasSuffix:LBIDText(LBID(31))] && [inOrder[2] hasSuffix:@"-"],
            inOrder);
    LBCheck(@"the later added first: the earlier takes it, the same in the end", [laterFirst isEqualToArray:inOrder],
            [NSString stringWithFormat:@"%@ / %@", laterFirst, inOrder]);
}

static void LBMoveCancelDiscard(void) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    Reminder *first = [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-10-20 18:00") error:NULL];
    LBSave(world.context, @"started");
    NSError *error = nil;
    Rescheduling *moved = [first lb_rescheduleToDate:LBMoment(@"2027-07-01") mileage:nil unit:nil note:@"away in June" by:world.anna
                                                  at:LBMoment(@"2026-10-21 08:00") error:&error];
    LBCheck(@"moved: what it was due on recorded with the move", [moved.fromDate isEqualToDate:LBMoment(@"2027-06-01")]
                && !moved.fromMileageQuantity && [first.dueDate isEqualToDate:LBMoment(@"2027-07-01")] && moved.madeBy == world.anna
                && [moved.note isEqualToString:@"away in June"] && LBIs(first.dueMileageQuantity, @"163000"),
            error ?: LBDue(first));
    LBCheck(@"saved", LBSave(world.context, @"moved"), nil);
    LBCheck(@"to where it is due is refused", ![first lb_rescheduleToDate:LBMoment(@"2027-07-01") mileage:nil unit:nil note:nil by:world.anna
                                                                          at:[NSDate date] error:&error], nil);
    Rescheduling *again = [first lb_rescheduleToDate:nil mileage:LBNumber(@"165000") unit:nil note:nil by:world.anna
                                                  at:LBMoment(@"2026-10-22 08:00") error:&error];
    LBCheck(@"moved again, by distance", LBIs(again.fromMileageQuantity, @"163000") && !again.fromDate
                && LBIs(first.dueMileageQuantity, @"165000") && first.reschedulings.count == 2, error);
    LBSave(world.context, @"moved again");

    Reminder *replacement = nil;
    LBCheck(@"cancelled, replaced", [first lb_cancelOn:LBMoment(@"2026-10-25") replacementDueDate:LBMoment(@"2027-09-01") mileage:nil unit:nil
                                                    by:world.anna at:LBMoment(@"2026-10-25 09:00") replacement:&replacement error:&error]
                && [first.cancelDate isEqualToDate:LBMoment(@"2026-10-25")] && replacement.replaced == first && replacement.schedule == oil
                && replacement.lb_isOpen && oil.lb_openReminder == replacement,
            error);
    LBCheck(@"saved", LBSave(world.context, @"cancelled"), nil);
    LBCheck(@"a cancelled one is not done", ![first lb_completeByEvent:nil next:NULL error:&error], nil);

    /* Discarded: what it closed reopened, the untouched next with it. */
    Service *service = LBService(world, nil, 30, @"2027-08-20 11:00", @"164000", @[ @"Oil change" ]);
    LBSave(world.context, @"the oil change");
    Reminder *next = replacement.lb_nextReminder;
    NSUUID *nextID = next.id;
    LBCheck(@"the replacement closed by it", replacement.event == service && next, nil);
    LBCheck(@"discarded", [service lb_discardKeepingNextReminders:nil error:&error], error);
    LBSave(world.context, @"discarded");
    LBCheck(@"the replacement reopened, its next deleted", replacement.lb_isOpen && !LBReminder(nextID, world), LBDue(replacement));

    /* A touched next: refused, until the owner says. */
    service = LBService(world, nil, 31, @"2027-08-21 11:00", @"164100", @[ @"Oil change" ]);
    LBSave(world.context, @"the oil change again");
    next = replacement.lb_nextReminder;
    next.note = @"Use 5W-30";
    LBSave(world.context, @"the next noted");
    LBCheck(@"discarding it is refused, nothing changed", ![service lb_discardKeepingNextReminders:nil error:&error]
                && error.code == LBProceduresErrorNextReminderTouched && [error.userInfo[LBNextRemindersErrorKey] containsObject:next]
                && !service.isDeleted && !replacement.lb_isOpen && !world.context.hasChanges,
            error);
    LBCheck(@"keeping the next is refused: a reminder is done only by an event", ![service lb_discardKeepingNextReminders:@YES error:&error]
                && error.code == LBProceduresErrorRefused && !world.context.hasChanges, error);
    LBCheck(@"deleting the next all the same: reopened", [service lb_discardKeepingNextReminders:@NO error:&error] && replacement.lb_isOpen
                && next.isDeleted, error);
    LBCheck(@"saved", LBSave(world.context, @"discarded, the next deleted"), nil);
}

/* What a schedule's reminders are, said a line each. */
static NSArray *LBStateOf(Schedule *schedule) {
    NSMutableArray *said = [NSMutableArray array];
    NSArray *reminders = [schedule.reminders.allObjects
        sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:NSStringFromSelector(@selector(setAt)) ascending:YES] ]];
    for (Reminder *reminder in reminders) {
        if (reminder.isDeleted) continue;
        [said addObject:[NSString stringWithFormat:@"%@ set %@ due %@ done %@ by %@", LBIDText(reminder.id), LBText(reminder.setAt),
                                                   LBDue(reminder), LBText(reminder.doneAt), LBIDText(reminder.event.id) ?: @"-"]];
    }
    return said;
}

/* The oil schedule started, then oil changes entered one by one in the
   order given: (id, moment, km) each. */
static LBWorld *LBEntered(NSArray<NSArray *> *changes, Schedule **schedule) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna at:LBMoment(@"2026-10-20 18:00")
                error:NULL];
    LBSave(world.context, @"started");
    for (NSArray *change in changes) {
        LBService(world, nil, [change[0] unsignedIntValue], change[1], change[2], @[ @"Oil change" ]);
        LBSave(world.context, @"an oil change");
    }
    *schedule = oil;
    return world;
}

static Service *LBServiceOf(LBWorld *world, unsigned n) {
    return LBFetchID([Service class], LBID(n), world.context);
}

/* Any order of entering, and moves after: the same as entering the events
   as they end up, afresh. */
static void LBOrders(void) {
    NSArray *changes = @[ @[ @30, @"2026-11-01 10:00", @"152000" ], @[ @31, @"2027-03-01 10:00", @"158000" ],
                          @[ @32, @"2027-09-01 10:00", @"166000" ] ];
    NSArray *orders = @[ @[ @0, @1, @2 ], @[ @0, @2, @1 ], @[ @1, @0, @2 ], @[ @1, @2, @0 ], @[ @2, @0, @1 ], @[ @2, @1, @0 ] ];
    Schedule *oil;
    NSArray *expected = LBStateOf((LBEntered(changes, &oil), oil));
    BOOL same = expected.count == 4;
    NSMutableArray *differs = [NSMutableArray array];
    for (NSArray *order in orders) {
        NSMutableArray *entered = [NSMutableArray array];
        for (NSNumber *i in order) [entered addObject:changes[i.unsignedIntegerValue]];
        LBWorld *world = LBEntered(entered, &oil);
        NSArray *state = LBStateOf(oil);
        if (![state isEqualToArray:expected]) {
            same = NO;
            [differs addObject:@[ order, state ]];
        }
        (void)world;
    }
    LBCheck(@"three oil changes entered in each of the six orders: the same reminders", same, differs.count ? differs : expected);

    /* Moved: the last one before the others; the same as entered so. */
    LBWorld *world = LBEntered(changes, &oil);
    Service *last = LBServiceOf(world, 32);
    last.timestamp = LBMoment(@"2026-10-25 10:00");
    last.mileageQuantity = LBNumber(@"151000");
    LBSave(world.context, @"the last moved first");
    NSArray *moved = LBStateOf(oil);
    Schedule *fresh;
    LBEntered(@[ @[ @31, @"2027-03-01 10:00", @"158000" ], @[ @32, @"2026-10-25 10:00", @"151000" ], @[ @30, @"2026-11-01 10:00", @"152000" ] ],
              &fresh);
    LBCheck(@"one moved before the others: as entered so afresh", [moved isEqualToArray:LBStateOf(fresh)],
            [NSString stringWithFormat:@"%@ / %@", moved, LBStateOf(fresh)]);

    /* Moved to another vehicle: as if never of this one. */
    Vehicle *polo = LBVehicle(world, 2, @"Polo");
    LBServiceOf(world, 30).vehicle = polo;
    LBSave(world.context, @"one moved to another vehicle");
    NSArray *away = LBStateOf(oil);
    LBEntered(@[ @[ @31, @"2027-03-01 10:00", @"158000" ], @[ @32, @"2026-10-25 10:00", @"151000" ] ], &fresh);
    LBCheck(@"one moved to another vehicle: as if never entered here", [away isEqualToArray:LBStateOf(fresh)],
            [NSString stringWithFormat:@"%@ / %@", away, LBStateOf(fresh)]);

    /* A touched next that a move would change: refused, nothing saved. */
    Reminder *open = oil.lb_openReminder;
    open.note = @"Use 5W-30";
    LBSave(world.context, @"the open one noted");
    Service *first = LBServiceOf(world, 32);
    first.timestamp = LBMoment(@"2027-04-01 10:00");
    NSError *error = nil;
    LBCheck(@"a move that would change a noted next is refused", ![world.context lb_completeRemindersOfChangedEvents:&error]
                && error.code == LBProceduresErrorNextReminderTouched, error);
    [world.context rollback];
}

/* A schedule changed (PROCESSES.md 11): a new one going on from it, its
   open reminder due anew, or, touched, cancelled and the new one started;
   the old one's past as it was, and nothing more of its own. */
static void LBContinue(void) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule");
    Reminder *first = [oil lb_startFrom:LBMoment(@"2026-06-01 10:00") mileage:LBNumber(@"148000") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-06-02 10:00") error:NULL];
    LBService(world, nil, 30, @"2027-05-20 11:00", @"162400", @[ @"Oil change" ]);
    LBSave(world.context, @"an oil change");
    Reminder *open = first.lb_nextReminder;
    NSUUID *openID = open.id;
    NSError *error = nil;
    Reminder *cancelled = nil;
    NSDate *now = LBMoment(@"2027-06-01 09:00");
    Schedule *often = [oil lb_continueWithTask:@"Oil change" expenseKind:nil checklist:nil interval:LBNumber(@"10000") unit:world.km
                                        months:6 note:@"older engine" by:world.anna at:now cancelled:&cancelled error:&error];
    LBCheck(@"changed: a new schedule going on from it, of the vehicle, its intervals and note",
            often && often.continued == oil && oil.continuation == often && often.vehicle == world.golf && often.duration == 6
                && LBIs(often.intervalQuantity, @"10000") && [often.note isEqualToString:@"older engine"]
                && [often.id isEqual:LBNamedUUID([@"continuation of " stringByAppendingString:oil.id.UUIDString.lowercaseString])],
            error);
    LBCheck(@"its open reminder goes with it, the same, due anew from where it is counted from: 6 months, 10000 km on",
            open.schedule == often && [open.id isEqual:openID] && !cancelled && [open.dueDate isEqualToDate:LBMoment(@"2027-11-20")]
                && LBIs(open.dueMileageQuantity, @"172400") && [open.countedFromDate isEqualToDate:LBMoment(@"2027-05-20")],
            LBDue(open));
    LBCheck(@"the old one keeps its past, and has none open", first.schedule == oil && first.event && !oil.lb_openReminder, nil);
    LBCheck(@"saved, the model's rules kept", LBSave(world.context, @"the change"), nil);
    LBCheck(@"changed again from the old one: refused", ![oil lb_continueWithTask:@"Oil change" expenseKind:nil checklist:nil
                                                                         interval:nil unit:nil months:3 note:nil by:world.anna
                                                                               at:now cancelled:NULL error:&error],
            nil);

    /* An oil change after: closes it in the new one, whose next is due by
       the new rule; the old one makes nothing. */
    LBService(world, nil, 31, @"2027-11-01 09:00", @"170500", @[ @"Oil change" ]);
    LBCheck(@"an oil change after the change, saved", LBSave(world.context, @"another oil change"), nil);
    Reminder *after = open.lb_nextReminder;
    NSUInteger oldOnes = 0;
    for (Reminder *reminder in oil.reminders) {
        if (!reminder.isDeleted) oldOnes++;
    }
    LBCheck(@"it closes the new one's, whose next is 6 months and 10000 km on",
            open.event && after.schedule == often && [after.dueDate isEqualToDate:LBMoment(@"2028-05-01")]
                && LBIs(after.dueMileageQuantity, @"180500") && oldOnes == 1,
            [NSString stringWithFormat:@"open %@ done %@ by %@, after %@ (%@), %lu old", LBDue(open), LBText(open.doneAt),
                                       open.event.id, after.id, after == open ? @"itself" : LBDue(after), (unsigned long)oldOnes]);

    /* Moved by hand, then changed: cancelled, and the new one started from
       where it was counted from. */
    LBCheck(@"moved by hand", [after lb_rescheduleToDate:LBMoment(@"2028-06-01") mileage:nil unit:nil note:@"away" by:world.anna
                                                       at:now error:&error] != nil,
            error);
    LBSave(world.context, @"the move");
    Schedule *filter = [often lb_continueWithTask:@"Oil and filter" expenseKind:nil checklist:nil interval:LBNumber(@"10000")
                                             unit:world.km months:6 note:nil by:world.anna at:now cancelled:&cancelled error:&error];
    Reminder *started = filter.lb_openReminder;
    LBCheck(@"changed, the moved one cancelled today, and the new one started from where it was counted from",
            filter && cancelled == after && [after.cancelDate isEqualToDate:LBMoment(@"2027-06-01")] && after.schedule == often
                && started && started != after && [started.dueDate isEqualToDate:LBMoment(@"2028-05-01")]
                && LBIs(started.dueMileageQuantity, @"180500") && [started.countedFromDate isEqualToDate:LBMoment(@"2027-11-01")],
            error ?: LBDue(started));
    LBCheck(@"saved", LBSave(world.context, @"the second change"), nil);
}

/* What a schedule plans (PROCESSES.md 12): by months exactly; by distance
   on the day the vehicle is expected there, 100 km a day over its last 90
   days; whichever first; a year ahead; worked out anew as it changes. */
static void LBPlanning(void) {
    LBWorld *world = LBNewWorld();
    LBReading(world, 20, @"2026-07-05 09:00", @"140200");
    LBReading(world, 21, @"2026-10-01 09:00", @"149000");
    Schedule *oil = LBOilSchedule(world, 10);
    Schedule *wash = LBOilSchedule(world, 11);
    wash.task = @"Wash";
    wash.intervalQuantity = nil;
    wash.intervalDistanceUnit = nil;
    wash.duration = 6;
    LBSave(world.context, @"two schedules, readings");
    NSDate *now = LBMoment(@"2026-10-01 12:00");
    NSDate *year = LBMoment(@"2027-10-01");
    Reminder *open = [oil lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:NULL];
    [wash lb_startFrom:nil mileage:nil unit:nil by:world.anna at:now error:NULL];
    LBSave(world.context, @"both started");
    NSNumber *rate = [world.golf lbKilometresADayAsOf:now];
    LBCheck(@"the vehicle goes 100 km a day over its last 90 days", rate && fabs(rate.doubleValue - 100) < 0.001, rate);
    BOOL estimated = NO;
    NSDate *day = [open lbDayAsOf:now estimated:&estimated];
    LBCheck(@"the open reminder falls on the day 164000 km is expected, before its date",
            [day isEqualToDate:LBMoment(@"2027-02-28")] && estimated, LBText(day));
    NSArray<LBPlannedReminder *> *planned = [oil lbPlannedUntil:year asOf:now];
    LBPlannedReminder *next = planned.firstObject;
    LBCheck(@"planned after it, a year ahead: one, at 179000 km, on the day expected", planned.count == 1
                && LBIs(next.dueMileage, @"179000") && next.dueUnit == world.km && [next.dueDate isEqualToDate:LBMoment(@"2028-02-28")]
                && [next.day isEqualToDate:LBMoment(@"2027-07-28")] && next.estimated,
            next ? LBText(next.day) : @"none");
    NSArray<LBPlannedReminder *> *washes = [wash lbPlannedUntil:year asOf:now];
    LBCheck(@"by months: six months on from the open one's date, exactly", washes.count == 1
                && [washes.firstObject.day isEqualToDate:LBMoment(@"2027-10-01")] && !washes.firstObject.estimated,
            washes.firstObject ? LBText(washes.firstObject.day) : @"none");

    /* Changed: every 10000 km; what it plans, at once otherwise. */
    Schedule *often = [oil lb_continueWithTask:@"Oil change" expenseKind:nil checklist:nil interval:LBNumber(@"10000") unit:world.km
                                        months:12 note:nil by:world.anna at:now cancelled:NULL error:NULL];
    LBSave(world.context, @"the change");
    planned = [often lbPlannedUntil:year asOf:now];
    LBCheck(@"changed, it plans otherwise: 169000 and 179000 km, on their days",
            planned.count == 2 && LBIs(planned[0].dueMileage, @"169000") && [planned[0].day isEqualToDate:LBMoment(@"2027-04-19")]
                && LBIs(planned[1].dueMileage, @"179000") && [planned[1].day isEqualToDate:LBMoment(@"2027-07-28")],
            [planned valueForKey:@"dueMileage"]);
    LBCheck(@"the old one plans nothing", [oil lbPlannedUntil:year asOf:now].count == 0, nil);

    /* No readings to tell by: by its distance, on no day, three. */
    Vehicle *polo = LBVehicle(world, 2, @"Polo");
    Schedule *tyres = LBOilSchedule(world, 12);
    tyres.vehicle = polo;
    tyres.task = @"Tyre rotation";
    [tyres setValue:nil forKey:@"duration"];
    tyres.intervalQuantity = LBNumber(@"10000");
    LBSave(world.context, @"a vehicle with no readings, a schedule by distance");
    [tyres lb_startFrom:now mileage:LBNumber(@"50000") unit:world.km by:world.anna at:now error:NULL];
    NSArray<LBPlannedReminder *> *undated = [tyres lbPlannedUntil:year asOf:now];
    LBCheck(@"with no readings to tell by: three, by distance, on no day",
            undated.count == 3 && LBIs(undated[0].dueMileage, @"70000") && !undated[0].day && LBIs(undated[2].dueMileage, @"90000"),
            [undated valueForKey:@"dueMileage"]);
}

/* Days where they are (PROCESSES.md: Days and time zones): an oil change
   at 02:30 on 1 June in Almaty, 21:30 on 31 May in UTC, is of 1 June, and
   so is what it makes due; the same moment logged in Berlin is of 31 May. */
static void LBTimeZones(void) {
    LBWorld *world = LBNewWorld();
    world.anna.timeZone = @"Asia/Almaty";
    Schedule *oil = LBOilSchedule(world, 10);
    LBSave(world.context, @"a schedule, its owner in Almaty");
    Reminder *first = [oil lb_startFrom:LBMoment(@"2026-01-10 10:00") mileage:LBNumber(@"140000") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-01-11 10:00") error:NULL];
    Service *service = LBService(world, nil, 30, @"2026-05-31 21:30", @"150000", @[ @"Oil change" ]);
    LBSave(world.context, @"an oil change at 02:30 in Almaty");
    LBCheck(@"an event of no zone of its own: its day where its owner lives", [LBEventDay(service) isEqualToDate:LBMoment(@"2026-06-01")],
            LBText(LBEventDay(service)));
    Reminder *next = first.lb_nextReminder;
    LBCheck(@"what it makes due counted from that day: 1 June, 12 months on",
            [next.countedFromDate isEqualToDate:LBMoment(@"2026-06-01")] && [next.dueDate isEqualToDate:LBMoment(@"2027-06-01")],
            LBDue(next));
    service.timeZone = @"Europe/Berlin";
    LBCheck(@"the same moment logged in Berlin: 31 May", [LBEventDay(service) isEqualToDate:LBMoment(@"2026-05-31")],
            LBText(LBEventDay(service)));
    LBCheck(@"the owner's today: where they live", [LBOwnerDay(world.golf, LBMoment(@"2026-05-31 21:30")) isEqualToDate:LBMoment(@"2026-06-01")],
            nil);
    LBCheck(@"a day given is its own, whatever the zone", [LBDayIn(LBMoment(@"2026-06-01"), @"America/Los_Angeles") isEqualToDate:LBMoment(@"2026-05-31")]
                && [LBDay(LBMoment(@"2026-06-01")) isEqualToDate:LBMoment(@"2026-06-01")],
            nil);
}

/* What a vehicle is: a bicycle uses no fuel and is never filled up; a car,
   or one stored before vehicles had kinds, uses one and was built in a
   year. A component fitted does the work of the task named as its kind,
   and wears from the reading it was fitted at. */
static BOOL LBRefused(NSManagedObjectContext *context) {
    NSError *error = nil;
    BOOL saved = [context lb_completeRemindersOfChangedEvents:&error] && [context lb_prepareForSave:&error] && [context save:&error];
    if (!saved) [context rollback];
    return !saved;
}

static void LBKindsAndComponents(void) {
    LBWorld *world = LBNewWorld();
    Vehicle *bike = LBMakeAsset([Vehicle class], world.anna, @"Surly", @"Long Haul Trucker", nil, [NSDate dateWithTimeIntervalSince1970:946684800], nil, nil, nil, NULL);
    bike.id = LBID(2);
    bike.vehicleName = @"Commuter";
    bike.lb_kind = @"Bicycle";
    LBCheck(@"a bicycle: no fuel, no year", LBSave(world.context, @"a bicycle"), nil);
    bike.fuel = @"Petrol";
    LBCheck(@"a bicycle that uses a fuel: refused", LBRefused(world.context), nil);
    Vehicle *car = LBVehicle(world, 3, @"Polo");
    car.lb_kind = @"Car";
    car.fuel = nil;
    LBCheck(@"a car that uses no fuel: refused", LBRefused(world.context), nil);
    world.golf.fuel = nil;
    LBCheck(@"one of no kind (stored before kinds) that uses no fuel: refused", LBRefused(world.context), nil);
    FillUp *fill = LBInsert([FillUp class], world.context);
    LBEvent(world, fill, bike, 5, @"2026-06-01 10:00");
    fill.mileageQuantity = LBNumber(@"1000");
    fill.mileageDistanceUnit = world.km;
    fill.volumeQuantity = LBNumber(@"1");
    fill.volumeVolumeUnit = LBFetchKey([VolumeUnit class], NSStringFromSelector(@selector(code)), @"L", world.context);
    fill.fuel = @"Petrol";
    fill.totalAmount = LBNumber(@"2");
    fill.totalCurrency = @"EUR";
    LBCheck(@"a bicycle filled up: refused", LBRefused(world.context), nil);

    /* A bicycle with no meter: its readings worked out from its trips,
       10 km and then 20 km on a trainer, its service between. */
    [world.context rollback];
    bike.hasNoMeter = YES;
    bike.meterUnit = nil;
    Trip *first = LBInsert([Trip class], world.context);
    LBEvent(world, first, bike, 6, @"2026-06-01 10:00");
    first.moment = LBMoment(@"2026-06-01 11:00");
    first.lengthQuantity = LBNumber(@"10");
    first.lengthDistanceUnit = world.km;
    Service *lubed = LBService(world, bike, 7, @"2026-06-02 10:00", @"999", @[ @"Lub Chain" ]);
    Trip *zwift = LBInsert([Trip class], world.context);
    LBEvent(world, zwift, bike, 8, @"2026-06-03 10:00");
    zwift.moment = LBMoment(@"2026-06-03 11:00");
    zwift.lengthQuantity = LBNumber(@"20");
    zwift.lengthDistanceUnit = world.km;
    zwift.isVirtual = YES;
    BOOL saved = LBSave(world.context, @"a bicycle's trips");
    LBCheck(@"no meter: its readings its trips' lengths added up: 0-10, the service at 10 (not the 999 said), 10-30",
            saved && LBIs(first.mileageQuantity, @"0") && LBIs(first.distanceQuantity, @"10") && LBIs(lubed.mileageQuantity, @"10")
                && LBIs(zwift.mileageQuantity, @"10") && LBIs(zwift.distanceQuantity, @"30"),
            [NSString stringWithFormat:@"%@-%@, %@, %@-%@", first.mileageQuantity, first.distanceQuantity, lubed.mileageQuantity,
                                       zwift.mileageQuantity, zwift.distanceQuantity]);

    /* The chain every 3000 km; a chain, a wheel and a tyre, units of a
       catalog's items. */
    Schedule *chain = LBInsert([Schedule class], world.context);
    chain.id = LBID(10);
    chain.vehicle = bike;
    chain.enteredBy = world.anna;
    chain.task = @"Chain";
    chain.intervalQuantity = LBNumber(@"3000");
    chain.intervalDistanceUnit = world.km;
    LBSave(world.context, @"the chain's schedule");
    Reminder *due = [chain lb_startFrom:LBMoment(@"2026-05-01 10:00") mileage:LBNumber(@"0") unit:world.km by:world.anna
                                     at:LBMoment(@"2026-05-01 18:00") error:NULL];
    LBSave(world.context, @"started");
    Catalog *parts = LBInsert([Catalog class], world.context);
    parts.id = LBID(50);
    parts.catalogName = @"Bike parts";
    parts.catalogOwner = world.anna;
    StockUnit * (^unitOf)(unsigned, NSString *, NSString *) = ^StockUnit *(unsigned n, NSString *name, NSString *kind) {
        Category *category = LBInsert([Category class], world.context);
        category.id = LBID(n + 1);
        category.categoryName = kind;
        category.catalog = parts;
        StockItem *item = LBInsert([StockItem class], world.context);
        item.id = LBID(n + 2);
        item.itemName = name;
        item.catalog = parts;
        item.category = category;
        item.created = [NSDate date];
        item.sku = [NSString stringWithFormat:@"BP-%u", n];
        StockUnit *unit = LBInsert([StockUnit class], world.context);
        unit.id = LBID(n + 3);
        unit.stockItem = item;
        return unit;
    };
    StockUnit *kmc = unitOf(60, @"KMC X9", @"Chain"), *wheel = unitOf(70, @"Shimano WH-R500", @"Wheel Set");
    StockUnit *tyre = unitOf(80, @"GravelKing+", @"Tyre"), *pads = unitOf(90, @"Shimano B01S", @"Brake pads");
    LBSave(world.context, @"the parts");
    ComponentChange * (^fit)(unsigned, NSString *, StockUnit *) = ^ComponentChange *(unsigned n, NSString *moment, StockUnit *unit) {
        ComponentChange *change = LBInsert([ComponentChange class], world.context);
        LBEvent(world, change, bike, n, moment);
        change.mileageQuantity = LBNumber(@"0");
        change.mileageDistanceUnit = world.km;
        change.stockUnit = unit;
        return change;
    };
    fit(100, @"2026-05-20 10:00", pads);
    LBSave(world.context, @"brake pads fitted");
    LBCheck(@"brake pads fitted close nothing of the chain's", due.lb_isOpen, nil);
    ComponentChange *chainOn = fit(101, @"2026-05-21 10:00", kmc);
    fit(102, @"2026-05-21 10:05", wheel).mountPosition = @"Rear";
    ComponentChange *tyreOn = fit(103, @"2026-05-21 10:10", tyre);
    tyreOn.host = wheel;
    tyreOn.mountPosition = @"Rear";
    tyreOn.skipsVirtualTrips = YES;
    LBCheck(@"fitted: a chain, a wheel, a tyre into the wheel; their readings the bicycle's then (0)", LBSave(world.context, @"fitted")
                && LBIs(chainOn.mileageQuantity, @"0") && [kmc lb_fittedTo] == bike && [tyre lb_fittedTo] == bike, chainOn.mileageQuantity);
    Reminder *next = due.lb_nextReminder;
    LBCheck(@"a chain fitted (a unit of a Chain) closes the chain's, the next due 3000 km on", due.event == chainOn && LBIs(next.dueMileageQuantity, @"3000"),
            LBDue(next));
    LBCheck(@"the chain wore 30 km (both trips); the tyre, on no virtual trip, 10", [[kmc lb_wornIn:world.km] isEqualToNumber:@30]
                && [[tyre lb_wornIn:world.km] isEqualToNumber:@10],
            [NSString stringWithFormat:@"%@, %@", [kmc lb_wornIn:world.km], [tyre lb_wornIn:world.km]]);
    /* The wheel taken off, a new chain on: the tyre goes with its wheel. */
    StockUnit *newer = unitOf(110, @"KMC X10", @"Chain");
    ComponentChange *swap = fit(111, @"2026-06-04 10:00", newer);
    swap.removedStockUnit = kmc;
    ComponentChange *off = fit(112, @"2026-06-04 10:05", pads);
    off.removedStockUnit = wheel;
    Trip *later = LBInsert([Trip class], world.context);
    LBEvent(world, later, bike, 113, @"2026-06-05 10:00");
    later.moment = LBMoment(@"2026-06-05 11:00");
    later.lengthQuantity = LBNumber(@"5");
    later.lengthDistanceUnit = world.km;
    LBCheck(@"removed, the old chain wears no more (30), off the bike; the tyre with its wheel (10); the new chain 5",
            LBSave(world.context, @"swapped") && [[kmc lb_wornIn:world.km] isEqualToNumber:@30] && ![kmc lb_fittedTo]
                && [[tyre lb_wornIn:world.km] isEqualToNumber:@10] && ![tyre lb_fittedTo] && [[newer lb_wornIn:world.km] isEqualToNumber:@5],
            [NSString stringWithFormat:@"%@ %@ %@", [kmc lb_wornIn:world.km], [tyre lb_wornIn:world.km], [newer lb_wornIn:world.km]]);
    ComponentChange *both = fit(120, @"2026-06-06 10:00", newer);
    both.removedStockUnit = newer;
    LBCheck(@"a change fitting and removing one unit: refused", LBRefused(world.context), nil);
}

/* Fuel per meter, and units that are assets fitted in others (docs/CSDP.md,
   A fill-up; A unit that is an asset). */
/* Refused, and why. */
static NSString *LBRefusedSave(NSManagedObjectContext *context) {
    NSError *error = nil;
    BOOL saved = [context lb_completeRemindersOfChangedEvents:&error] && [context lb_prepareForSave:&error] && [context save:&error];
    if (!saved) [context rollback];
    return saved ? nil : LBSaid(error);
}

static FillUp *LBFull(LBWorld *world, Asset *asset, unsigned n, NSString *moment, NSString *reading, DistanceUnit *unit, NSString *litres) {
    FillUp *fill = LBInsert([FillUp class], world.context);
    LBEvent(world, fill, (Vehicle *)asset, n, moment);
    fill.mileageQuantity = LBNumber(reading);
    fill.mileageDistanceUnit = unit;
    fill.volumeQuantity = LBNumber(litres);
    fill.volumeVolumeUnit = LBFetchKey([VolumeUnit class], NSStringFromSelector(@selector(code)), @"L", world.context);
    fill.fuel = @"Petrol";
    fill.station = @"Shell";
    fill.totalAmount = LBNumber(@"10");
    fill.totalCurrency = @"EUR";
    fill.filledTheTank = YES;
    return fill;
}

static void LBFuelAndHierarchy(void) {
    LBWorld *world = LBNewWorld();
    DistanceUnit *hours = LBUnit(@"h", world.context);
    NSDate *day = [NSDate dateWithTimeIntervalSince1970:946684800];
    Asset *generator = LBMakeAsset([Asset class], world.anna, @"Honda", @"EU22i", nil, day, nil, nil, nil, NULL);
    generator.id = LBID(2);
    generator.vehicleName = @"Generator";
    generator.meterUnit = hours;
    generator.fuel = @"Petrol";
    LBFull(world, generator, 10, @"2026-06-01 10:00", @"200", hours, @"3");
    FillUp *second = LBFull(world, generator, 11, @"2026-06-08 10:00", @"210", hours, @"5");
    LBFull(world, world.golf, 12, @"2026-06-01 10:00", @"1000", world.km, @"40");
    FillUp *golfs = LBFull(world, world.golf, 13, @"2026-06-08 10:00", @"1600", world.km, @"36");
    LBCheck(@"a generator, no vehicle, filled up", LBSave(world.context, @"fill-ups"), nil);
    NSError *error = nil;
    ORMQueryResult *result = [LogbookQueries fullTankConsumptionInContext:world.context error:&error];
    NSMutableDictionary *of = [NSMutableDictionary dictionary];
    for (NSArray *row in result.rows) if (row.count > 3) of[row[0]] = row[3];
    LBCheck(@"consumption per its meter: the generator's 5 L over 10 h, 0.5 L/h; the Golf's 36 L over 600 km, 6 L/100 km",
            [of[second.id] isEqual:LBNumber(@"0.5")] && [of[golfs.id] isEqual:LBNumber(@"6")], of);
    NSString *perHour = [[[LBVehicleSummary alloc] initWithVehicle:(Vehicle *)generator] consumption];
    NSString *perKm = [[[LBVehicleSummary alloc] initWithVehicle:world.golf] consumption];
    LBCheck(@"and said so: 0.50 L/h, 6.00 L/100 km", [perHour isEqualToString:@"0.50 L/h"] && [perKm isEqualToString:@"6.00 L/100 km"],
            [NSString stringWithFormat:@"%@, %@", perHour, perKm]);
    Trip *trip = LBInsert([Trip class], world.context);
    LBEvent(world, trip, (Vehicle *)generator, 14, @"2026-06-09 10:00");
    trip.mileageQuantity = LBNumber(@"210");
    trip.mileageDistanceUnit = hours;
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"a trip of what is no vehicle: refused, as no vehicle's", [why containsString:@"Trips, tyre sets and tyre changes are a vehicle's."], why);

    /* A power station, its battery an asset fitted in it; a tray the
       battery goes into later. */
    Asset *station = LBMakeAsset([Asset class], world.anna, @"EcoFlow", @"River 2 Pro", @"R2P-0042", day, nil, nil, nil, NULL);
    station.id = LBID(20);
    station.vehicleName = @"River power";
    station.meterUnit = LBUnit(@"cycles", world.context);
    Asset *battery = LBMakeAsset([Asset class], world.anna, @"EcoFlow", @"River 2 Pro Extra Battery", @"EB-0107", day, nil, nil, nil, NULL);
    battery.id = LBID(21);
    battery.vehicleName = @"River battery";
    battery.meterUnit = station.meterUnit;
    LBSave(world.context, @"the station and its battery");
    ComponentChange * (^change)(unsigned, Asset *, NSString *, StockUnit *) = ^ComponentChange *(unsigned n, Asset *on, NSString *moment, StockUnit *unit) {
        ComponentChange *made = LBInsert([ComponentChange class], world.context);
        LBEvent(world, made, (Vehicle *)on, n, moment);
        made.mileageQuantity = LBNumber(@"0");
        made.mileageDistanceUnit = on.meterUnit;
        made.stockUnit = unit;
        return made;
    };
    change(30, station, @"2026-07-01 10:00", battery.stockUnit);
    LBCheck(@"the battery fitted: in the station, one of its components",
            LBSave(world.context, @"fitted") && battery.parent == station && [station.components isEqualToSet:[NSSet setWithObject:battery]],
            battery.parent.vehicleName);
    change(31, battery, @"2026-07-02 10:00", station.stockUnit);
    why = LBRefusedSave(world.context);
    LBCheck(@"the station fitted in its own battery: refused, a cycle", [why containsString:@"An asset is not fitted in something fitted in it."], why);
    change(32, station, @"2026-07-02 10:00", station.stockUnit);
    why = LBRefusedSave(world.context);
    LBCheck(@"the station fitted in itself: refused", [why containsString:@"No asset is fitted in itself"], why);
    Asset *spare = LBMakeNewAsset([Asset class], world.anna, @"Spare battery", day, NULL);
    spare.meterUnit = station.meterUnit;
    spare.vehicleName = @"Spare battery";
    ComponentChange *off = change(33, station, @"2026-07-03 10:00", spare.stockUnit);
    off.removedStockUnit = battery.stockUnit;
    LBCheck(@"replaced, the battery is in nothing; the spare in the station",
            LBSave(world.context, @"replaced") && !battery.parent && spare.parent == station, battery.parent.vehicleName);
    Asset *tray = LBMakeNewAsset([Asset class], world.anna, @"Tray", day, NULL);
    tray.meterUnit = station.meterUnit;
    tray.vehicleName = @"Tray";
    change(34, station, @"2026-07-04 10:00", tray.stockUnit);
    ComponentChange *into = change(35, station, @"2026-07-04 10:05", battery.stockUnit);
    into.host = tray.stockUnit;
    LBCheck(@"fitted into the tray on the station: in the station", LBSave(world.context, @"into the tray") && battery.parent == station,
            battery.parent.vehicleName);
    Asset *fan = LBMakeNewAsset([Asset class], world.anna, @"Fan", day, NULL);
    fan.meterUnit = station.meterUnit;
    fan.vehicleName = @"Fan";
    change(36, station, @"2026-07-05 10:00", fan.stockUnit).removedStockUnit = tray.stockUnit;
    LBCheck(@"the tray removed, the battery goes with it", LBSave(world.context, @"the tray off") && !battery.parent && !tray.parent,
            battery.parent.vehicleName);

    /* What a record concerns (docs/CSDP.md, step 3, 11): its asset, and
       what that was fitted in at its moment, however deep. A cell fitted
       in the battery while the battery was in the station. */
    Asset *cell = LBMakeNewAsset([Asset class], world.anna, @"Cell", day, NULL);
    cell.meterUnit = station.meterUnit;
    cell.vehicleName = @"Cell";
    change(37, battery, @"2026-07-01 11:00", cell.stockUnit);
    Failure * (^failed)(unsigned, Asset *, NSString *) = ^Failure *(unsigned n, Asset *of, NSString *moment) {
        Failure *made = LBInsert([Failure class], world.context);
        LBEvent(world, made, (Vehicle *)of, n, moment);
        made.failureMode = @"Low output";
        made.failureImpact = @"Degraded";
        made.mileageQuantity = LBNumber(@"0");
        made.mileageDistanceUnit = of.meterUnit;
        return made;
    };
    Failure *beforeFit = failed(40, battery, @"2026-06-30 10:00");
    Failure *whileFitted = failed(41, battery, @"2026-07-02 10:00");
    Failure *ofTheCell = failed(42, cell, @"2026-07-02 11:00");
    Failure *whileOff = failed(43, battery, @"2026-07-03 12:00");
    Failure *inTheTray = failed(44, battery, @"2026-07-04 12:00");
    Failure *afterTheTray = failed(45, battery, @"2026-07-05 12:00");
    LBCheck(@"the battery's failures and the cell's saved", LBSave(world.context, @"failures"), LBRefusedSave(world.context));
    NSArray * (^names)(Record *) = ^NSArray *(Record *record) { return [record.lb_concerns valueForKey:@"vehicleName"]; };
    LBCheck(@"before it was fitted: the battery's alone", [names(beforeFit) isEqualToArray:@[ @"River battery" ]], names(beforeFit));
    LBCheck(@"while fitted: the station's too", [names(whileFitted) isEqualToArray:@[ @"River battery", @"River power" ]], names(whileFitted));
    LBCheck(@"the cell's, in the battery in the station: all three", [names(ofTheCell) isEqualToArray:@[ @"Cell", @"River battery", @"River power" ]],
            names(ofTheCell));
    LBCheck(@"once removed: the battery's alone", [names(whileOff) isEqualToArray:@[ @"River battery" ]], names(whileOff));
    LBCheck(@"in the tray on the station: the station's (the change's asset), not the tray's",
            [names(inTheTray) isEqualToArray:@[ @"River battery", @"River power" ]], names(inTheTray));
    LBCheck(@"gone with the tray: the battery's alone", [names(afterTheTray) isEqualToArray:@[ @"River battery" ]], names(afterTheTray));
    NSMutableSet *stationFailures = [NSMutableSet set];
    for (Record *record in station.lb_concerningRecords) {
        if ([record isKindOfClass:[Failure class]]) [stationFailures addObject:record];
    }
    LBCheck(@"the station's records: the failures while fitted, the cell's among them, none other",
            [stationFailures isEqualToSet:[NSSet setWithObjects:whileFitted, ofTheCell, inTheTray, nil]],
            [[stationFailures valueForKey:@"id"] description]);
    NSSet *batteryRecords = [NSSet setWithArray:battery.lb_concerningRecords];
    LBCheck(@"the battery's: all its own, and the cell's",
            [[NSSet setWithObjects:beforeFit, whileFitted, ofTheCell, whileOff, inTheTray, afterTheTray, nil] isSubsetOfSet:batteryRecords]
                && [batteryRecords isEqualToSet:[battery.records setByAddingObject:ofTheCell]],
            @(batteryRecords.count));

    /* A service of the station repairs a failure while the battery was in
       it, the battery off it now; not one while it was off. */
    Service *repair = LBService(world, (Vehicle *)station, 46, @"2026-07-06 10:00", @"0", @[]);
    repair.mileageDistanceUnit = station.meterUnit;
    repair.maintenanceType = [MaintenanceType lb_named:LBCorrectiveImmediate inContext:world.context];
    [repair addFailuresObject:whileFitted];
    [repair addFailuresObject:ofTheCell];
    LBCheck(@"a repair of failures while fitted, the battery off it now: saved", LBSave(world.context, @"the station's repair"),
            LBRefusedSave(world.context));
    [repair addFailuresObject:whileOff];
    why = LBRefusedSave(world.context);
    LBCheck(@"a repair of one while it was off: refused", [why containsString:@"repairs only its failures"], why);
}

/* Maintenance plans (docs/CSDP.md, A maintenance plan). */
static PlanTask *LBPlanTask(LBWorld *world, StockItem *item, unsigned n, NSString *task, Checklist *checklist, NSString *km, int32_t months) {
    PlanTask *plan = LBInsert([PlanTask class], world.context);
    plan.id = LBID(n);
    plan.stockItem = item;
    plan.task = task;
    plan.checklist = checklist;
    if (km) {
        plan.intervalQuantity = LBNumber(km);
        plan.intervalDistanceUnit = world.km;
    }
    if (months > 0) plan.duration = months;
    return plan;
}

/* The asset's schedule of the plan task: the one not ended, else the
   latest ended. */
static Schedule *LBFollowing(Asset *asset, PlanTask *plan) {
    Schedule *found = nil;
    for (Schedule *schedule in plan.schedules) {
        if (schedule.vehicle != asset || schedule.isDeleted) continue;
        if (!schedule.endedOn) return schedule;
        found = schedule;
    }
    return found;
}

static NSString *LBWarned(NSManagedObject *object) {
    NSMutableArray *said = [NSMutableArray array];
    if ([object respondsToSelector:@selector(orm_deonticViolations)]) {
        for (NSError *each in [(id)object orm_deonticViolations]) [said addObject:each.localizedDescription ?: @""];
    }
    return [said componentsJoinedByString:@"; "];
}

static void LBPlans(void) {
    LBWorld *world = LBNewWorld();
    NSDate *day = LBMoment(@"2000-01-01");
    Asset *first = LBMakeAsset([Asset class], world.anna, @"EcoFlow", @"River 2 Pro", @"R2P-0042", day, nil, nil, nil, NULL);
    first.id = LBID(20);
    first.vehicleName = @"River power";
    first.meterUnit = LBUnit(@"cycles", world.context);
    LBSave(world.context, @"a power station");
    StockItem *river = first.stockUnit.stockItem;
    Checklist *battery = LBInsert([Checklist class], world.context);
    battery.id = LBID(21);
    battery.checklistName = @"Battery check";
    battery.user = world.anna;
    PlanTask *check = LBPlanTask(world, river, 22, nil, battery, nil, 6);
    PlanTask *firmware = LBPlanTask(world, river, 23, @"Firmware update", nil, nil, 12);
    LBCheck(@"the maker's plan for the River 2 Pro: a battery check every 6 months, a firmware update every 12", LBSave(world.context, @"the plan"),
            nil);
    Schedule *checked = LBFollowing(first, check), *updated = LBFollowing(first, firmware);
    LBCheck(@"the station there before follows it: its schedules the plan's, each started", checked.checklist == battery && checked.duration == 6
                && [updated.task isEqualToString:@"Firmware update"] && updated.duration == 12 && checked.lb_openReminder && updated.lb_openReminder,
            [NSString stringWithFormat:@"%@ %d, %@ %d", checked.checklist.checklistName, checked.duration, updated.task, updated.duration]);
    Asset *second = LBMakeAsset([Asset class], world.anna, @"EcoFlow", @"River 2 Pro", @"R2P-0043", day, nil, nil, nil, NULL);
    second.id = LBID(24);
    second.vehicleName = @"River two";
    second.meterUnit = first.meterUnit;
    LBSave(world.context, @"a second station");
    Reminder *due = LBFollowing(second, firmware).lb_openReminder;
    LBCheck(@"one added after follows it from when it came in: its update due 12 months on, 2001-01-01",
            second.stockUnit.stockItem == river && [LBText(due.dueDate) hasPrefix:@"2001-01-01"], LBDue(due));
    firmware.duration = 24;
    LBSave(world.context, @"the plan revised");
    LBCheck(@"the plan revised (every 24 months): both stations' schedules follow it",
            LBFollowing(first, firmware).duration == 24 && LBFollowing(second, firmware).duration == 24,
            [NSString stringWithFormat:@"%d %d", LBFollowing(first, firmware).duration, LBFollowing(second, firmware).duration]);
    NSError *error = nil;
    Schedule *changed = [updated lb_continueWithTask:@"Firmware update" expenseKind:nil checklist:nil interval:nil unit:nil months:36 note:nil
                                                  by:world.anna at:[NSDate date] cancelled:NULL error:&error];
    LBCheck(@"a plan's schedule changed by its owner: refused, the plan is changed in Stock", !changed && [error.localizedDescription containsString:@"maker's plan"],
            error.localizedDescription);

    /* Moved and cancelled: recorded, and warned of. */
    Rescheduling *moved = [due lb_rescheduleToDate:LBMoment(@"2001-03-01") mileage:nil unit:nil note:nil by:world.anna at:[NSDate date] error:&error];
    BOOL saved = moved && LBSave(world.context, @"moved");
    LBCheck(@"a plan's reminder moved: saved, and warned of", saved && [LBWarned(moved) containsString:@"The maker's plan ought to be kept"], LBWarned(moved) ?: error);
    Reminder *open = LBFollowing(first, check).lb_openReminder;
    saved = [open lb_cancelOn:nil replacementDueDate:nil mileage:nil unit:nil by:world.anna at:[NSDate date] replacement:NULL error:&error]
            && LBSave(world.context, @"cancelled");
    LBCheck(@"a plan's reminder cancelled: saved, and warned of", saved && [LBWarned(open) containsString:@"A plan's reminder ought not to be cancelled"], LBWarned(open) ?: error);

    /* A second schedule of the same plan task: refused. */
    Schedule *twice = LBInsert([Schedule class], world.context);
    twice.id = LBID(25);
    twice.vehicle = first;
    twice.enteredBy = world.anna;
    twice.planTask = check;
    twice.checklist = battery;
    twice.duration = 6;
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"an asset following a plan task twice: refused", [why containsString:@"An asset follows each plan task once at a time."], why);

    /* A plan by kilometres for what counts cycles, and by no time: refused. */
    LBPlanTask(world, river, 26, @"Fan clean", nil, @"1000", 0);
    why = LBRefusedSave(world.context);
    LBCheck(@"a plan by km for a station metered in cycles: refused, said so", [why containsString:@"counted in km"], why);

    /* A chain's plan, brought to the bicycle it is fitted to. */
    Vehicle *bike = LBMakeAsset([Vehicle class], world.anna, @"Surly", @"Long Haul Trucker", nil, day, nil, nil, nil, NULL);
    bike.id = LBID(30);
    bike.vehicleName = @"Commuter";
    bike.lb_kind = @"Bicycle";
    bike.meterUnit = world.km;
    LBSave(world.context, @"a bicycle");
    Catalog *catalog = river.catalog;
    StockItem * (^itemOf)(unsigned, NSString *) = ^StockItem *(unsigned n, NSString *name) {
        StockItem *item = LBInsert([StockItem class], world.context);
        item.id = LBID(n);
        item.itemName = name;
        item.catalog = catalog;
        item.created = [NSDate date];
        item.sku = [NSString stringWithFormat:@"PL-%u", n];
        return item;
    };
    StockUnit * (^unitOf)(unsigned, StockItem *) = ^StockUnit *(unsigned n, StockItem *item) {
        StockUnit *unit = LBInsert([StockUnit class], world.context);
        unit.id = LBID(n);
        unit.stockItem = item;
        return unit;
    };
    StockItem *chains = itemOf(36, @"KMC X9");
    StockUnit *kmc = unitOf(37, chains);
    PlanTask *chainPlan = LBPlanTask(world, chains, 31, @"Chain", nil, @"3000", 0);
    LBSave(world.context, @"a chain and its plan");
    ComponentChange * (^change)(unsigned, NSString *, NSString *, StockUnit *) = ^ComponentChange *(unsigned n, NSString *moment, NSString *km, StockUnit *unit) {
        ComponentChange *made = LBInsert([ComponentChange class], world.context);
        LBEvent(world, made, bike, n, moment);
        made.mileageQuantity = LBNumber(km);
        made.mileageDistanceUnit = world.km;
        made.stockUnit = unit;
        return made;
    };
    change(32, @"2026-08-01 10:00", @"3900", kmc);
    LBSave(world.context, @"the chain fitted");
    Schedule *chainSchedule = LBFollowing(bike, chainPlan);
    LBCheck(@"the chain fitted brings its plan: the bicycle's chain due 3000 km on, at 6900", LBIs(chainSchedule.lb_openReminder.dueMileageQuantity, @"6900"),
            LBDue(chainSchedule.lb_openReminder));
    StockUnit *another = unitOf(33, chains);
    change(34, @"2026-10-01 10:00", @"6800", another).removedStockUnit = kmc;
    LBSave(world.context, @"a new chain of the same");
    Reminder *next = LBFollowing(bike, chainPlan).lb_openReminder;
    LBCheck(@"replaced by another of its item: the change did the work, the next due at 9800", LBIs(next.dueMileageQuantity, @"9800"), LBDue(next));
    StockUnit *belt = unitOf(39, itemOf(38, @"Gates CDX belt"));
    change(35, @"2026-11-01 10:00", @"7000", belt).removedStockUnit = another;
    Reminder *wasOpen = next;
    saved = LBSave(world.context, @"a belt");
    Schedule *ended = LBFollowing(bike, chainPlan);
    LBCheck(@"the chain taken off for a belt: its schedule ended, its reminder cancelled, none made; no warning",
            saved && ended.endedOn && wasOpen.cancelDate && !ended.lb_openReminder && !LBWarned(wasOpen).length,
            [NSString stringWithFormat:@"ended %@, cancelled %@, open %@, warned %@", ended.endedOn, wasOpen.cancelDate,
                                       LBDue(ended.lb_openReminder), LBWarned(wasOpen)]);
    change(40, @"2026-11-20 10:00", @"7400", unitOf(41, chains)).removedStockUnit = belt;
    saved = LBSave(world.context, @"a chain again");
    Schedule *again = LBFollowing(bike, chainPlan);
    LBCheck(@"a chain fitted again: a new schedule follows the plan, the chain due at 10400; the ended one as it was",
            saved && again != ended && !again.endedOn && LBIs(again.lb_openReminder.dueMileageQuantity, @"10400") && !ended.lb_openReminder,
            LBDue(again.lb_openReminder));

    /* A plan task deleted: its schedules' reminders gone. */
    Schedule *secondCheck = LBFollowing(second, check);
    Reminder *checkDue = secondCheck.lb_openReminder;
    [world.context deleteObject:check];
    LBCheck(@"a plan task deleted: the stations' schedules of it ended, their reminders cancelled",
            LBSave(world.context, @"the check gone") && secondCheck.endedOn && checkDue.cancelDate && !secondCheck.lb_openReminder,
            [NSString stringWithFormat:@"%@ %@", secondCheck.endedOn, checkDue.cancelDate]);
}

/* Equipment classes, criticality, disposal and state (docs/CSDP.md, An
   asset). */
static void LBClasses(void) {
    LBWorld *world = LBNewWorld();
    NSFetchRequest *kinds = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([VehicleKind class])];
    NSArray *names = [[[world.context executeFetchRequest:kinds error:NULL] valueForKey:@"name"] sortedArrayUsingSelector:@selector(compare:)];
    LBCheck(@"every store starts with the vehicle kinds, classes: Bicycle, Car, Motorcycle", [names isEqual:(@[ @"Bicycle", @"Car", @"Motorcycle" ])],
            names);
    world.golf.lb_kind = @"Car";
    LBCheck(@"a vehicle's kind, by name: its class, a VehicleKind", LBSave(world.context, @"the Golf a car")
                && [world.golf.kind isKindOfClass:[VehicleKind class]] && [world.golf.kind.name isEqualToString:@"Car"]
                && [world.golf.kind.power isEqualToString:@"Engine"],
            world.golf.kind.name);
    EquipmentClass *generators = LBInsert([EquipmentClass class], world.context);
    generators.name = @"Generator";
    generators.equipmentCategory = @"Electrical";
    ClassAttributeUnit *power = LBInsert([ClassAttributeUnit class], world.context);
    power.id = LBID(40);
    power.equipmentClass = generators;
    power.classAttribute = @"Rated power";
    power.attributeUnit = @"kW";
    NSDate *day = LBMoment(@"2024-04-10");
    Asset *generator = LBMakeAsset([Asset class], world.anna, @"Honda", @"EU22i", nil, day, nil, nil, nil, NULL);
    generator.id = LBID(41);
    generator.vehicleName = @"Generator";
    generator.meterUnit = LBUnit(@"h", world.context);
    generator.equipmentClass = generators;
    AssetRating *rated = LBInsert([AssetRating class], world.context);
    rated.id = LBID(42);
    rated.asset = generator;
    rated.classAttribute = @"Rated power";
    rated.rating = LBNumber(@"2.2");
    generator.criticality = @"High";
    BOOL saved = LBSave(world.context, @"a generator");
    LBCheck(@"a generator of the class Generator (Electrical), rated 2.2 kW; in service", saved && generator.equipmentClass == generators
                && LBIs(generator.assetRatings.anyObject.rating, @"2.2") && [generator.lb_state isEqualToString:@"In service"],
            generator.lb_state);
    LBCheck(@"critical, with no schedule: saved, and warned of", [LBWarned(generator) containsString:@"A critical asset ought to have preventive work planned"], LBWarned(generator));
    Schedule *oil = LBInsert([Schedule class], world.context);
    oil.id = LBID(43);
    oil.vehicle = generator;
    oil.enteredBy = world.anna;
    oil.task = @"Oil change";
    oil.duration = 12;
    [oil lb_startFrom:nil mileage:nil unit:nil by:world.anna at:[NSDate date] error:NULL];
    LBCheck(@"given a schedule: no warning", LBSave(world.context, @"its oil") && !LBWarned(generator).length, LBWarned(generator));
    world.golf.equipmentClass = generators;
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"a vehicle of a class: refused, its kind is its class", [why containsString:@"A vehicle's class is its kind"], why);
    generator.equipmentClass = world.golf.kind;
    why = LBRefusedSave(world.context);
    LBCheck(@"an asset that is no vehicle of a vehicle kind: refused", [why containsString:@"A vehicle kind (car, motorcycle, bicycle) is no equipment class."], why);
    generator.disposalDate = LBMoment(@"2024-01-01");
    why = LBRefusedSave(world.context);
    LBCheck(@"disposed of before it was acquired: refused, by the dates", [why containsString:@"An asset is disposed of on or after the day it was acquired."], why);
    generator.disposalDate = LBMoment(@"2026-05-02");
    LBCheck(@"disposed of: Disposed", LBSave(world.context, @"scrapped") && [generator.lb_state isEqualToString:@"Disposed"], generator.lb_state);
}

/* Failures, downtime and labour (docs/CSDP.md, A failure; Downtime; A
   service). */
static void LBFailuresAndDowntime(void) {
    LBWorld *world = LBNewWorld();
    DistanceUnit *hours = LBUnit(@"h", world.context);
    NSDate *day = LBMoment(@"2024-04-10");
    Asset *generator = LBMakeAsset([Asset class], world.anna, @"Honda", @"EU22i", nil, day, nil, nil, nil, NULL);
    generator.id = LBID(2);
    generator.vehicleName = @"Generator";
    generator.meterUnit = hours;
    generator.fuel = @"Petrol";
    LBSave(world.context, @"a generator");
    Failure *failed = LBInsert([Failure class], world.context);
    LBEvent(world, failed, (Vehicle *)generator, 63, @"2026-11-20 17:50");
    failed.failureMode = @"Fails to start on demand";
    failed.failureMechanism = @"Contamination";
    failed.failureCause = @"Operation";
    failed.detectionMethod = @"On demand";
    failed.failureImpact = @"Critical";
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"a failure of a metered asset at no reading: refused", [why containsString:@"A failure of an asset with a meter says the reading it failed at."], why);
    failed = LBInsert([Failure class], world.context);
    LBEvent(world, failed, (Vehicle *)generator, 63, @"2026-11-20 17:50");
    failed.failureMode = @"Fails to start on demand";
    failed.failureCause = @"Operation";
    failed.failureImpact = @"Critical";
    failed.mileageQuantity = LBNumber(@"212");
    failed.mileageDistanceUnit = hours;
    Downtime *down = LBInsert([Downtime class], world.context);
    LBEvent(world, down, (Vehicle *)generator, 64, @"2026-11-20 17:50");
    down.failure = failed;
    LBCheck(@"the generator failed to start, at 212 h (Operation, Critical); down since: Out of service", LBSave(world.context, @"failed")
                && [generator.lb_state isEqualToString:@"Out of service"],
            generator.lb_state);
    down.endedAt = LBMoment(@"2026-11-20 17:00");
    why = LBRefusedSave(world.context);
    LBCheck(@"a downtime ending before it started: refused", [why containsString:@"Downtime ends after it starts."], why);

    /* The repair: Ben's 0.75 h and a garage's 40 EUR, a spark plug. */
    Service *repair = LBService(world, (Vehicle *)generator, 61, @"2026-11-22 10:00", @"214", @[ @"Spark plug replacement" ]);
    repair.mileageDistanceUnit = hours;
    User *ben = LBInsert([User class], world.context);
    ben.email = @"ben@example.org";
    Labour *own = LBInsert([Labour class], world.context);
    own.id = LBID(62);
    own.service = repair;
    own.worker = ben;
    own.workTime = LBNumber(@"0.75");
    Labour *bill = LBInsert([Labour class], world.context);
    bill.id = LBID(65);
    bill.service = repair;
    bill.garage = @"Garage Müller";
    bill.labourCostAmount = LBNumber(@"40");
    bill.labourCostCurrency = @"EUR";
    [repair addFailuresObject:failed];
    down.endedAt = LBMoment(@"2026-11-22 10:45");
    LBCheck(@"repaired: its labour (Ben's 0.75 h, the garage's 40 EUR); its cost 50 + 40 = 90 EUR; the downtime over, in service",
            LBSave(world.context, @"repaired") && LBIs(repair.totalAmount, @"90") && [failed.services containsObject:repair]
                && [generator.lb_state isEqualToString:@"In service"],
            [NSString stringWithFormat:@"%@ %@", repair.totalAmount, generator.lb_state]);
    ServiceItem *plugs = LBInsert([ServiceItem class], world.context);
    plugs.id = LBID(64);
    plugs.task = @"Spark plugs";
    plugs.costAmount = LBNumber(@"12");
    plugs.chargedAmount = LBNumber(@"13");
    plugs.chargedCurrency = @"USD";
    plugs.service = repair;
    LBCheck(@"a task done with a cost, no currency given: saved in the service's currency; what the card was charged kept in its own",
            LBSave(world.context, @"item") && [plugs.costCurrency isEqualToString:@"EUR"] && [plugs.chargedCurrency isEqualToString:@"USD"],
            [NSString stringWithFormat:@"%@ %@", plugs.costCurrency, plugs.chargedCurrency]);
    plugs.costCurrency = @"USD";
    why = LBRefusedSave(world.context);
    LBCheck(@"a task's cost in another currency than the service's: refused, said in the rule's note",
            [why containsString:@"A task's cost is in its work order's currency."], why);
    repair.currency = @"GBP";
    LBCheck(@"the service's currency changed: its task's cost and its labour's in it too; what the card was charged kept",
            LBSave(world.context, @"currency changed") && [plugs.costCurrency isEqualToString:@"GBP"]
                && [bill.labourCostCurrency isEqualToString:@"GBP"] && [plugs.chargedCurrency isEqualToString:@"USD"],
            [NSString stringWithFormat:@"%@ %@ %@", plugs.costCurrency, bill.labourCostCurrency, plugs.chargedCurrency]);
    repair.currency = @"EUR";
    LBSave(world.context, @"currency back");
    bill.worker = ben;
    why = LBRefusedSave(world.context);
    LBCheck(@"a labour by a user and a garage: refused", why.length && [why containsString:@"Labour"], why);
    Labour *nothing = LBInsert([Labour class], world.context);
    nothing.id = LBID(66);
    nothing.service = repair;
    nothing.worker = ben;
    why = LBRefusedSave(world.context);
    LBCheck(@"a labour of no time and no cost: refused", [why containsString:@"Labour says the time it took or what it cost."], why);
    bill.labourCostCurrency = @"USD";
    why = LBRefusedSave(world.context);
    LBCheck(@"a labour's cost in another currency than its service's: refused", [why containsString:@"A labour's cost is in its service's currency"], why);

    /* Repairs only of its asset or what is fitted in it, after the failure. */
    Failure *golfs = LBInsert([Failure class], world.context);
    LBEvent(world, golfs, world.golf, 70, @"2026-11-01 08:00");
    golfs.failureMode = @"Fails to start on demand";
    golfs.failureImpact = @"Degraded";
    golfs.mileageQuantity = LBNumber(@"1000");
    golfs.mileageDistanceUnit = world.km;
    LBSave(world.context, @"the Golf's failure");
    [repair addFailuresObject:golfs];
    why = LBRefusedSave(world.context);
    LBCheck(@"a repair of another asset's failure: refused", [why containsString:@"repairs only its failures"], why);
    Failure *later = LBInsert([Failure class], world.context);
    LBEvent(world, later, (Vehicle *)generator, 71, @"2026-11-25 08:00");
    later.failureMode = @"Fails to start on demand";
    later.failureImpact = @"Incipient";
    later.mileageQuantity = LBNumber(@"220");
    later.mileageDistanceUnit = hours;
    [repair addFailuresObject:later];
    why = LBRefusedSave(world.context);
    LBCheck(@"a repair before the failure: refused", [why containsString:@"A failure is repaired after it happened."], why);

    /* Its starter battery, an asset fitted in it, failed: the generator's
       service repairs it. */
    Asset *battery = LBMakeNewAsset([Asset class], world.anna, @"Starter battery", day, NULL);
    battery.id = LBID(72);
    battery.vehicleName = @"Starter battery";
    battery.lb_hasNoMeter = YES;
    ComponentChange *fitted = LBInsert([ComponentChange class], world.context);
    LBEvent(world, fitted, (Vehicle *)generator, 73, @"2026-11-01 09:00");
    fitted.mileageQuantity = LBNumber(@"200");
    fitted.mileageDistanceUnit = hours;
    fitted.stockUnit = battery.stockUnit;
    Failure *flat = LBInsert([Failure class], world.context);
    LBEvent(world, flat, (Vehicle *)battery, 74, @"2026-11-21 08:00");
    flat.failureMode = @"Fails to start on demand";
    flat.failureImpact = @"Critical";
    [repair addFailuresObject:flat];
    LBCheck(@"a repair of a failure of an asset fitted in its asset: saved", LBSave(world.context, @"the battery repaired")
                && battery.parent == generator && [flat.services containsObject:repair],
            battery.parent.vehicleName);
}

/* Work requests and work orders' states (docs/CSDP.md, A work request; A
   service). */
static void LBWorkOrders(void) {
    LBWorld *world = LBNewWorld();
    Schedule *oil = LBOilSchedule(world, 2);
    LBSave(world.context, @"the oil's schedule");
    Reminder *due = [oil lb_startFrom:LBMoment(@"2026-01-01 10:00") mileage:LBNumber(@"10000") unit:world.km by:world.anna
                                   at:LBMoment(@"2026-01-01 18:00") error:NULL];
    LBSave(world.context, @"started");
    WorkRequest *asked = LBInsert([WorkRequest class], world.context);
    asked.id = LBID(60);
    asked.vehicle = world.golf;
    asked.enteredBy = world.anna;
    asked.requestedAt = LBMoment(@"2026-11-20 18:00");
    asked.requestedBy = world.anna;
    asked.title = @"Oil light on";
    asked.priority = @"Urgent";
    User *ben = LBInsert([User class], world.context);
    ben.email = @"ben@example.org";
    Service *order = LBInsert([Service class], world.context);
    order.id = LBID(61);
    order.vehicle = world.golf;
    order.enteredBy = world.anna;
    order.currency = @"EUR";
    order.workState = LBWorkPlanned;
    order.maintenanceType = [MaintenanceType lb_named:LBPreventivePredetermined inContext:world.context];
    order.plannedDate = LBMoment(@"2026-11-22");
    order.assignee = ben;
    order.workRequest = asked;
    ServiceItem *item = LBInsert([ServiceItem class], world.context);
    item.id = LBID(62);
    item.task = @"Oil change";
    item.service = order;
    LBCheck(@"a work order planned from a request, assigned to Ben: no moment, reading or driver yet; Maintenance, its type's kind",
            LBSave(world.context, @"planned") && !order.timestamp && [order.serviceKind.name isEqualToString:@"Maintenance"],
            order.serviceKind.name);
    LBCheck(@"planned, it does not do the oil's work", due.lb_isOpen, nil);
    order.workState = LBWorkDone;
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"done with no moment, reading or driver: refused", [why containsString:@"Work done says when it was done."]
                && [why containsString:@"Work done on a metered asset says its reading."] && [why containsString:@"Work done says who did it."],
            why);
    /* The refusal rolled it back: done again, now with all it needs. */
    order.workState = LBWorkDone;
    order.timestamp = LBMoment(@"2026-11-22 10:00");
    order.driver = world.anna;
    order.mileageQuantity = LBNumber(@"24000");
    order.mileageDistanceUnit = world.km;
    LBCheck(@"done at 24000 km: it closes the oil's reminder", LBSave(world.context, @"done") && !due.lb_isOpen && due.event == order,
            LBDue(due));
    order.maintenanceType = [MaintenanceType lb_named:LBCorrectiveImmediate inContext:world.context];
    LBCheck(@"made corrective: a Repair", LBSave(world.context, @"corrective") && [order.serviceKind.name isEqualToString:@"Repair"],
            order.serviceKind.name);
    asked.turnedDownOn = LBMoment(@"2026-11-21");
    why = LBRefusedSave(world.context);
    LBCheck(@"a request ordered and turned down: refused", [why containsString:@"turned down"], why);

    /* A fill-up still happened at a moment; only done work repairs. */
    FillUp *fill = LBInsert([FillUp class], world.context);
    fill.id = LBID(70);
    fill.vehicle = world.golf;
    fill.enteredBy = world.anna;
    fill.driver = world.anna;
    fill.mileageQuantity = LBNumber(@"24100");
    fill.mileageDistanceUnit = world.km;
    fill.volumeQuantity = LBNumber(@"30");
    fill.volumeVolumeUnit = LBFetchKey([VolumeUnit class], NSStringFromSelector(@selector(code)), @"L", world.context);
    fill.fuel = @"Petrol";
    fill.station = @"Shell";
    fill.totalAmount = LBNumber(@"50");
    fill.totalCurrency = @"EUR";
    why = LBRefusedSave(world.context);
    LBCheck(@"a fill-up at no moment: refused", [why containsString:@"Every event but a service not yet done happened"], why);
    Failure *broke = LBInsert([Failure class], world.context);
    LBEvent(world, broke, world.golf, 71, @"2026-11-23 08:00");
    broke.failureMode = @"Fails to start on demand";
    broke.failureImpact = @"Critical";
    broke.mileageQuantity = LBNumber(@"24200");
    broke.mileageDistanceUnit = world.km;
    Service *later = LBInsert([Service class], world.context);
    later.id = LBID(72);
    later.vehicle = world.golf;
    later.enteredBy = world.anna;
    later.currency = @"EUR";
    later.workState = LBWorkDraft;
    later.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:world.context];
    [later addFailuresObject:broke];
    why = LBRefusedSave(world.context);
    LBCheck(@"a draft order repairing a failure: refused, only work done repairs", [why containsString:@"Only work done repairs a failure"], why);
}

/* Work asked for, decided (LBWorkRequests.h); an order put off; several
   orders changed at once (LBOrdersChange.h); what is due together
   (LBDueTogether.h); an asset's details (LBAssetDetails.h). */
static void LBWorkDecided(void) {
    LBWorld *world = LBNewWorld();
    NSManagedObjectContext *context = world.context;
    User *ben = LBInsert([User class], context);
    ben.email = @"ben@example.org";
    VehicleDriver *drives = [world.golf lb_shareWithEmail:ben.email error:NULL];
    drives.id = LBID(110);
    LBCheck(@"the Golf shared with Ben", drives && LBSave(context, @"shared"), nil);
    WorkRequest *asked = [WorkRequest lb_newOfAsset:world.golf by:ben inContext:context];
    asked.title = @"Mirror cracked";
    asked.priority = @"Urgent";
    asked.note = @"The left one.";
    WorkRequest *wish = [WorkRequest lb_newOfAsset:world.golf by:ben inContext:context];
    wish.title = @"New mats";
    LBCheck(@"two requests of Ben's saved, open; the urgent one first; the owner's to decide, not Ben's", LBSave(context, @"asked")
                && [[WorkRequest lb_ofAssets:@[ world.golf ] filter:LBRequestsOpen] isEqualToArray:(@[ asked, wish ])]
                && [wish.priority isEqual:@"Normal"] && [asked lb_isDecidedBy:world.anna] && ![asked lb_isDecidedBy:ben],
            [[WorkRequest lb_ofAssets:@[ world.golf ] filter:LBRequestsOpen] valueForKey:@"lbTitle"]);
    NSError *error = nil;
    LBCheck(@"one turned down: answered, no longer open", [wish lb_turnDown:&error] && LBSave(context, @"turned down") && !wish.lb_isOpen
                && [wish.lbStateText hasPrefix:@"Turned down"]
                && [[WorkRequest lb_ofAssets:@[ world.golf ] filter:LBRequestsAnswered] isEqualToArray:@[ wish ]],
            error ?: (id)wish.lbStateText);
    LBCheck(@"turned down, no order of it", ![wish lb_newOrderBy:world.anna error:&error] && error.localizedDescription.length, error);
    LBCheck(@"asked again: open", [wish lb_askAgain:&error] && LBSave(context, @"asked again") && wish.lb_isOpen, error);
    Service *order = [asked lb_newOrderBy:world.anna error:&error];
    LBCheck(@"a work order of the urgent one: a draft, its title and note, corrective immediate", order && LBSave(context, @"ordered")
                && [order.title isEqual:@"Mirror cracked"] && [order.note isEqual:@"The left one."] && [order.workState isEqual:LBWorkDraft]
                && [order.maintenanceType.name isEqual:LBCorrectiveImmediate] && asked.service == order && !asked.lb_isOpen,
            error ?: (id)asked.lbStateText);
    LBCheck(@"ordered, not ordered twice", ![asked lb_newOrderBy:world.anna error:&error], error);
    /* Planned for today, asked for today: its day is a UTC day, before the
       moment it was asked for. */
    order.workState = LBWorkPlanned;
    order.plannedDate = LBLocalDay([NSDate date]);
    LBCheck(@"planned for the very day it was asked for: saved", LBSave(context, @"planned for today"), LBRefusedSave(context));

    /* Several at once. */
    Service *other = [Service lb_newDraftOfAsset:world.golf by:world.anna];
    other.title = @"Wash";
    LBSave(context, @"a second order");
    LBOrdersChange *change = [[LBOrdersChange alloc] initWithOrders:@[ order, other ] by:world.anna];
    LBCheck(@"two orders to change: nothing ticked, nothing to do; either of Anna and Ben", !change.canApply && !change.date
                && [[NSSet setWithArray:change.assignees] isEqualToSet:[NSSet setWithObjects:world.anna, ben, nil]],
            change.summary);
    change.changesDate = YES;
    change.date = LBMoment(@"2030-05-02");
    change.changesAssignee = YES;
    change.assignee = ben;
    LBCheck(@"a day and Ben: said so", change.canApply && [change.summary hasPrefix:@"2 work orders: planned for "] && [change.summary hasSuffix:@"assigned to ben@example.org."],
            change.summary);
    NSArray *planned = [change apply];
    LBCheck(@"applied: both on the day, Ben's, planned; the draft the one it planned", [planned isEqualToArray:@[ other ]] && LBSave(context, @"changed")
                && [order.plannedDate isEqual:change.date] && order.assignee == ben && [other.workState isEqual:LBWorkPlanned],
            [planned valueForKey:@"title"]);
    LBCheck(@"not Ben's to change", [LBOrdersChange problemWithOrders:@[ order ] by:ben].length, nil);

    /* Put off: out of a job. */
    LBCheck(@"in no job: not put off", ![order lb_putOffTo:LBMoment(@"2030-06-01") by:world.anna error:&error], error);
    Job *job = [Job lb_newEnteredBy:world.anna inContext:context];
    job.title = @"Mirrors";
    order.job = job;
    [order lb_addTask:@"Replace the mirror" cost:nil];
    LBSave(context, @"in a job");
    Service *again = [order lb_putOffTo:LBMoment(@"2030-06-01") by:ben error:&error];
    LBCheck(@"put off by Ben, whose it is: cancelled in the job; again on its own, a draft for the day, Ben's, its task and request with it",
            again && LBSave(context, @"put off") && [order.workState isEqual:LBWorkCancelled] && order.job == job && !again.job
                && again.raisedAgainFrom == order && [again.workState isEqual:LBWorkDraft] && [again.plannedDate isEqual:LBMoment(@"2030-06-01")]
                && again.assignee == ben && asked.service == again && !order.workRequest
                && [[again.serviceItems.allObjects valueForKey:@"task"] isEqualToArray:@[ @"Replace the mirror" ]],
            error ?: (id)again.workState);
    LBCheck(@"cancelled, not put off again", ![order lb_putOffTo:LBMoment(@"2030-07-01") by:world.anna error:&error], error);

    /* Due together: the update of two power stations, due on one day; the
       one with an order of it already left out. One in use before the plan was
       starts it now: due in a year. */
    NSDate *day = [NSDate dateWithTimeIntervalSinceNow:-360 * 86400.0];
    NSMutableArray<Asset *> *stations = [NSMutableArray array];
    PlanTask *firmware = nil, *later = nil;
    for (unsigned n = 0; n < 4; n++) {
        Asset *station = LBMakeAsset([Asset class], world.anna, @"EcoFlow", @"River 2 Pro", [NSString stringWithFormat:@"R2P-%u", n], LBLocalDay(day), nil, nil, nil,
                                     NULL);
        station.id = LBID(120 + n);
        station.vehicleName = [NSString stringWithFormat:@"River %u", n];
        station.meterUnit = LBUnit(@"cycles", context);
        LBSave(context, @"a station");
        if (n > 0) {
            [stations addObject:station];
            continue;
        }
        firmware = LBPlanTask(world, station.stockUnit.stockItem, 130, @"Firmware update", nil, nil, 12);
        later = LBPlanTask(world, station.stockUnit.stockItem, 131, @"Fan clean", nil, nil, 36);
        LBSave(context, @"their plan");
    }
    NSArray<LBDueTogether *> *due = [LBDueTogether ofAssets:stations asOf:[NSDate date]];
    LBCheck(@"the update due together on the three, the fan's (in years) not", due.count == 1 && due.firstObject.planTask == firmware
                && [[NSSet setWithArray:due.firstObject.assets] isEqualToSet:[NSSet setWithArray:stations]] && later.schedules.count == 4
                && [due.firstObject.lbWork isEqual:@"Firmware update"] && [due.firstObject.lbCountText isEqual:@"3 assets"],
            [due valueForKey:@"lbWork"]);
    Service *update = [Service lb_newDraftOfAsset:stations[0] by:world.anna];
    update.title = @"Firmware update";
    [update lb_raiseFrom:[due.firstObject reminderOfAsset:stations[0]]];
    LBCheck(@"an order raised from one's reminder: its task, and it is due together no longer", LBSave(context, @"raised")
                && [[update.serviceItems.anyObject task] isEqual:@"Firmware update"]
                && [LBDueTogether ofAssets:stations asOf:[NSDate date]].firstObject.assets.count == 2,
            nil);

    /* Details. */
    EquipmentClass *kind = stations[1].lb_class;
    if (!kind) {
        [stations[1] setValue:(kind = LBInsert([EquipmentClass class], context)) forKey:@"equipmentClass"];
        kind.name = @"Power station";
        stations[2].equipmentClass = kind;
    }
    LBCheck(@"a detail with no unit: refused, said", ![kind lb_addAttribute:@"Rated power" unit:@" " error:&error] && error.localizedDescription.length, error);
    LBCheck(@"Rated power, in kW: every one of the class has it, with no value", [kind lb_addAttribute:@" Rated power" unit:@"kW" error:&error]
                && stations[1].lb_details.count == 1 && !stations[2].lb_details.firstObject.value
                && [stations[2].lb_details.firstObject.name isEqual:@"Rated power"],
            error);
    LBCheck(@"not twice", ![kind lb_addAttribute:@"rated power" unit:@"W" error:&error], error);
    stations[1].lb_details.firstObject.value = LBNumber(@"0.8");
    LBCheck(@"its value: the one's alone", LBSave(context, @"rated") && [stations[1].lb_details.firstObject.value isEqual:LBNumber(@"0.8")]
                && [stations[1].lb_details.firstObject.lbText hasSuffix:@"kW"] && !stations[2].lb_details.firstObject.value,
            stations[1].lb_details.firstObject.lbText);
    stations[1].lb_details.firstObject.value = nil;
    LBCheck(@"emptied: no value, the detail still the class's", LBSave(context, @"emptied") && stations[1].assetRatings.count == 0
                && stations[1].lb_details.count == 1,
            nil);
}

/* Condition-based work and warranties (docs/CSDP.md, Checklists and
   inspections; A document). */
static void LBConditionBased(void) {
    LBWorld *world = LBNewWorld();
    Checklist *check = LBInsert([Checklist class], world.context);
    check.id = LBID(80);
    check.checklistName = @"Monthly check";
    check.user = world.anna;
    Question *lights = LBInsert([Question class], world.context);
    lights.id = LBID(81);
    lights.checklist = check;
    lights.questionText = @"Which of these are not working?";
    lights.position = 1;
    lights.answerKind = @"Any of";
    Option *lowBeams = LBInsert([Option class], world.context);
    lowBeams.id = LBID(82);
    lowBeams.question = lights;
    lowBeams.optionText = @"Low beams";
    lowBeams.position = 1;
    lowBeams.task = @"Lamp replacement";
    Option *horn = LBInsert([Option class], world.context);
    horn.id = LBID(83);
    horn.question = lights;
    horn.optionText = @"Horn";
    horn.position = 2;
    Question *health = LBInsert([Question class], world.context);
    health.id = LBID(84);
    health.checklist = check;
    health.questionText = @"Battery health";
    health.position = 2;
    health.answerKind = @"Measurement";
    health.measureUnit = @"%";
    health.lowerLimit = LBNumber(@"80");
    health.task = @"Battery replacement";
    LBCheck(@"a checklist: an option calling for a lamp, a measurement at least 80%", LBSave(world.context, @"the checklist"), nil);
    Inspection *looked = LBInsert([Inspection class], world.context);
    LBEvent(world, looked, world.golf, 85, @"2026-11-01 09:00");
    looked.checklist = check;
    looked.mileageQuantity = LBNumber(@"24000");
    looked.mileageDistanceUnit = world.km;
    Answer *seen = LBInsert([Answer class], world.context);
    seen.id = LBID(86);
    seen.inspection = looked;
    seen.question = lights;
    [seen addOptionsObject:lowBeams];
    [seen addOptionsObject:horn];
    Answer *measured = LBInsert([Answer class], world.context);
    measured.id = LBID(87);
    measured.inspection = looked;
    measured.question = health;
    measured.reading = LBNumber(@"76");
    BOOL saved = LBSave(world.context, @"the inspection");
    LBCheck(@"inspected: the low beams out, the battery at 76%: a work request each, for its task, when and by whom it was",
            saved && [seen.workRequest.title isEqualToString:@"Lamp replacement"] && [measured.workRequest.title isEqualToString:@"Battery replacement"]
                && [seen.workRequest.requestedAt isEqualToDate:looked.timestamp] && seen.workRequest.requestedBy == world.anna
                && seen.workRequest.vehicle == world.golf,
            [NSString stringWithFormat:@"%@, %@", seen.workRequest.title, measured.workRequest.title]);
    WorkRequest *battery = measured.workRequest;
    measured.reading = LBNumber(@"85");
    LBCheck(@"corrected to 85%, within its limits: its request taken back", LBSave(world.context, @"corrected") && !measured.workRequest
                && !battery.managedObjectContext,
            measured.workRequest.title);
    seen.workRequest.turnedDownOn = LBMoment(@"2026-11-02");
    LBSave(world.context, @"turned down");
    [seen removeOptionsObject:lowBeams];
    LBCheck(@"one turned down stays as it was when the answer changes", LBSave(world.context, @"the horn only")
                && seen.workRequest.turnedDownOn,
            seen.workRequest);
    Answer *wrong = LBInsert([Answer class], world.context);
    wrong.id = LBID(88);
    wrong.inspection = looked;
    wrong.question = lights;
    wrong.reading = LBNumber(@"3");
    NSString *why = LBRefusedSave(world.context);
    LBCheck(@"a reading of an any-of question: refused", [why containsString:@"a reading, or yes or no, only so"], why);

    /* Warranties: until a date or a usage; a chain's, its unit's. */
    StockItem *chain = LBInsert([StockItem class], world.context);
    chain.id = LBID(90);
    chain.itemName = @"KMC X9";
    chain.catalog = world.golf.stockUnit.stockItem.catalog;
    chain.created = [NSDate date];
    chain.sku = @"W-1";
    StockUnit *unit = LBInsert([StockUnit class], world.context);
    unit.id = LBID(91);
    unit.stockItem = chain;
    Document *warranty = LBInsert([Document class], world.context);
    warranty.id = LBID(92);
    warranty.vehicle = world.golf;
    warranty.enteredBy = world.anna;
    warranty.documentKind = @"Warranty";
    warranty.issuer = @"KMC";
    warranty.documentNumber = @"W-0001";
    warranty.date = LBMoment(@"2026-08-01");
    warranty.expiresOnDate = LBMoment(@"2027-08-01");
    warranty.validUntilQuantity = LBNumber(@"5000");
    warranty.validUntilDistanceUnit = world.km;
    warranty.covered = unit;
    LBCheck(@"a chain's warranty: until 2027-08-01 or 5000 km, covering its unit", LBSave(world.context, @"the warranty")
                && warranty.covered == unit,
            nil);
    warranty.covered = world.golf.stockUnit;
    why = LBRefusedSave(world.context);
    LBCheck(@"one covering an asset's unit: refused, the asset's documents are its own", [why containsString:@"an asset's documents are the asset's"], why);
}

/* A reading of an asset in hours. */
static void LBHours(LBWorld *world, Asset *asset, unsigned n, NSString *moment, NSString *hours) {
    MeterReading *reading = LBInsert([MeterReading class], world.context);
    LBEvent(world, reading, (Vehicle *)asset, n, moment);
    reading.mileageQuantity = LBNumber(hours);
    reading.mileageDistanceUnit = asset.meterUnit;
}

static Failure *LBFailed(LBWorld *world, Asset *asset, unsigned n, NSString *moment, NSString *hours, NSString *mode, NSString *until) {
    Failure *failure = LBInsert([Failure class], world.context);
    LBEvent(world, failure, (Vehicle *)asset, n, moment);
    failure.failureMode = mode;
    failure.failureImpact = @"Critical";
    if (hours) {
        failure.mileageQuantity = LBNumber(hours);
        failure.mileageDistanceUnit = asset.meterUnit;
    }
    if (until) {
        Downtime *down = LBInsert([Downtime class], world.context);
        LBEvent(world, down, (Vehicle *)asset, n + 1, moment);
        down.failure = failure;
        down.endedAt = LBMoment(until);
    }
    return failure;
}

static Reminder *LBDueOn(LBWorld *world, Asset *asset, unsigned n, NSString *task, NSString *due) {
    Reminder *reminder = LBInsert([Reminder class], world.context);
    reminder.id = LBID(n);
    reminder.vehicle = asset;
    reminder.enteredBy = world.anna;
    reminder.task = task;
    reminder.setAt = LBMoment(@"2025-10-01 08:00");
    reminder.dueDate = LBMoment(due);
    return reminder;
}

static BOOL LBNear(NSNumber *number, double value) {
    return number && fabs(number.doubleValue - value) < 0.001;
}

/* The maintenance indicators (EN 15341; docs/CSDP.md, Indicators): a
   generator's November. */
static void LBMaintenanceIndicators(void) {
    NSTimeZone *zone = [NSTimeZone defaultTimeZone];
    [NSTimeZone setDefaultTimeZone:[NSTimeZone timeZoneForSecondsFromGMT:0]];
    LBWorld *world = LBNewWorld();
    EquipmentClass *generators = LBInsert([EquipmentClass class], world.context);
    generators.name = @"Generator";
    Asset *generator = LBMakeAsset([Asset class], world.anna, @"Honda", @"EU22i", nil, LBMoment(@"2024-04-10"), nil, nil, nil, NULL);
    generator.id = LBID(2);
    generator.vehicleName = @"Generator";
    generator.meterUnit = LBUnit(@"h", world.context);
    generator.fuel = @"Petrol";
    generator.equipmentClass = generators;
    generator.criticality = @"High";
    LBHours(world, generator, 3, @"2025-10-31 18:00", @"150");
    LBHours(world, generator, 4, @"2025-11-28 18:00", @"260");
    LBHours(world, generator, 5, @"2025-12-03 18:00", @"275");
    /* Two failures, down 40 h 55 min and 4 h; a planned stop of 2 h for a
       service; a failure in October, before the period. */
    LBFailed(world, generator, 10, @"2025-11-20 17:50", @"212", @"Fails to start on demand", @"2025-11-22 10:45");
    LBFailed(world, generator, 12, @"2025-11-25 08:00", @"230", @"Fails to start on demand", @"2025-11-25 12:00");
    LBFailed(world, generator, 14, @"2025-10-20 08:00", @"140", @"Low output", @"2025-10-20 09:00");
    Service *preventive = LBService(world, (Vehicle *)generator, 20, @"2025-11-10 08:00", @"170", @[ @"Oil change" ]);
    preventive.mileageDistanceUnit = generator.meterUnit;
    Labour *oil = LBInsert([Labour class], world.context);
    oil.id = LBID(21);
    oil.service = preventive;
    oil.worker = world.anna;
    oil.workTime = LBNumber(@"0.25");
    Downtime *stop = LBInsert([Downtime class], world.context);
    LBEvent(world, stop, (Vehicle *)generator, 22, @"2025-11-10 08:00");
    stop.forService = preventive;
    stop.wasPlanned = YES;
    stop.endedAt = LBMoment(@"2025-11-10 10:00");
    Service *repair = LBService(world, (Vehicle *)generator, 23, @"2025-11-22 10:00", @"214", @[ @"Spark plug replacement" ]);
    repair.mileageDistanceUnit = generator.meterUnit;
    repair.maintenanceType = [MaintenanceType lb_named:LBCorrectiveImmediate inContext:world.context];
    Labour *plug = LBInsert([Labour class], world.context);
    plug.id = LBID(24);
    plug.service = repair;
    plug.worker = world.anna;
    plug.workTime = LBNumber(@"0.75");
    /* Open at the month's end: one planned (1.5 h), one in December's
       future; one cancelled. */
    Service *planned = LBInsert([Service class], world.context);
    LBEvent(world, planned, (Vehicle *)generator, 25, @"2025-11-27 09:00");
    planned.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:world.context];
    planned.workState = LBWorkPlanned;
    planned.plannedDate = LBMoment(@"2025-12-05");
    planned.currency = @"EUR";
    Labour *planning = LBInsert([Labour class], world.context);
    planning.id = LBID(26);
    planning.service = planned;
    planning.worker = world.anna;
    planning.workTime = LBNumber(@"1.5");
    Service *cancelled = LBInsert([Service class], world.context);
    LBEvent(world, cancelled, (Vehicle *)generator, 27, @"2025-11-12 09:00");
    cancelled.maintenanceType = [MaintenanceType lb_named:LBCorrectiveDeferred inContext:world.context];
    cancelled.workState = LBWorkCancelled;
    cancelled.currency = @"EUR";
    /* Reminders due in November: one done the day before, one two days
       late, one cancelled; one due in December. */
    LBDueOn(world, generator, 30, @"Oil change", @"2025-11-15").doneAt = LBMoment(@"2025-11-14 16:00");
    LBDueOn(world, generator, 31, @"Air filter", @"2025-11-20").doneAt = LBMoment(@"2025-11-22 10:00");
    LBDueOn(world, generator, 32, @"Valve clearance", @"2025-11-25").cancelDate = LBMoment(@"2025-11-24");
    LBDueOn(world, generator, 33, @"Spark plugs", @"2025-12-10");
    /* Its starter battery, fitted in it, failed with no downtime. */
    Asset *battery = LBMakeNewAsset([Asset class], world.anna, @"Starter battery", LBMoment(@"2024-04-10"), NULL);
    battery.id = LBID(40);
    battery.vehicleName = @"Starter battery";
    battery.lb_hasNoMeter = YES;
    ComponentChange *fitted = LBInsert([ComponentChange class], world.context);
    LBEvent(world, fitted, (Vehicle *)generator, 41, @"2025-10-01 09:00");
    fitted.mileageQuantity = LBNumber(@"120");
    fitted.mileageDistanceUnit = generator.meterUnit;
    fitted.stockUnit = battery.stockUnit;
    LBFailed(world, battery, 42, @"2025-11-21 08:00", nil, @"Low output", nil);
    BOOL saved = LBSave(world.context, @"the generator's November");
    LBCheck(@"a generator's November: failures, downtime, services, open orders, reminders; its battery's failure", saved
                && battery.parent == generator, LBRefusedSave(world.context));

    LBIndicators *november = [LBIndicators indicatorsOfAsset:generator from:LBMoment(@"2025-11-01") to:LBMoment(@"2025-11-30")];
    double down = 40 + 55.0 / 60 + 4 + 2, up = 720 - down;
    LBCheck(@"November: kept 720 h; down 46.9 h, after failures 44.9 h; up the rest", fabs(november.keptHours - 720) < 0.001
                && fabs(november.downHours - down) < 0.001 && fabs(november.failureDownHours - (down - 2)) < 0.001
                && fabs(november.upHours - up) < 0.001,
            november.row);
    LBCheck(@"three failures, its battery's among them (not October's): MTBF up / 3, MTTR 44.9 / 3; available up / 720",
            november.failures == 3 && LBNear(november.mtbfHours, up / 3) && LBNear(november.mttrHours, (down - 2) / 3)
                && LBNear(november.availability, up / 720),
            november.row);
    LBCheck(@"preventive: half the services' cost (50 of 100 EUR), a quarter of their labour (0.25 of 1 h)",
            LBIs(november.maintenanceCost, @"100") && [november.currency isEqualToString:@"EUR"] && LBNear(november.preventiveCostShare, 0.5)
                && LBNear(november.preventiveLabourShare, 0.25),
            november.row);
    LBCheck(@"used 110 h (150 to 260): 100 EUR / 110 h", LBIs(november.usage, @"110") && [november.usageUnit isEqualToString:@"h"]
                && LBNear(november.costPerUsage, 100.0 / 110),
            november.row);
    LBCheck(@"the backlog at its end: the planned order, 1.5 h (not the cancelled one)", november.backlog == 1
                && fabs(november.backlogHours - 1.5) < 0.001,
            november.row);
    LBCheck(@"schedule compliance: one of the three due on time (late, cancelled, December's not counted)",
            november.remindersDue == 3 && november.remindersOnTime == 1 && LBNear(november.scheduleCompliance, 1.0 / 3), november.row);
    LBIndicators *before = [LBIndicators indicatorsOfAsset:generator from:LBMoment(@"2025-10-20") to:LBMoment(@"2025-10-31")];
    LBCheck(@"October's last 12 days: October's failure, down 1 h; none of November's; the order not yet entered", before.failures == 1
                && fabs(before.downHours - 1) < 0.001 && before.backlog == 0 && fabs(before.keptHours - 288) < 0.001,
            before.row);
    LBIndicators *golf = [LBIndicators indicatorsOfAsset:world.golf from:LBMoment(@"2025-11-01") to:LBMoment(@"2025-11-30")];
    LBCheck(@"the Golf's November: nothing recorded, available all of it; no MTBF, no compliance", LBNear(golf.availability, 1)
                && !golf.mtbfHours && !golf.scheduleCompliance && !golf.row[@"MTBF"],
            golf.row);
    LBIndicators *both = [LBIndicators sumOf:@[ november, golf ]];
    LBCheck(@"summed (a class's): 3 failures over 1440 h kept, available (1440 - 46.9) / 1440", both.failures == 3
                && LBNear(both.availability, (1440 - down) / 1440) && LBNear(both.mtbfHours, (1440 - down) / 3)
                && LBIs(both.maintenanceCost, @"100"),
            both.row);
    NSArray *modes = LBFailuresByMode(@[ generator, battery ], LBMoment(@"2025-11-01"), LBMoment(@"2025-11-30"));
    LBCheck(@"failures by mode: Fails to start on demand twice, 44.9 h down; Low output once (the battery's), none",
            modes.count == 2 && [modes[0][@"Mode"] isEqualToString:@"Fails to start on demand"] && [modes[0][@"Failures"] integerValue] == 2
                && LBNear(modes[0][@"MTTR"], (down - 2) / 2) && [modes[1][@"Mode"] isEqualToString:@"Low output"]
                && LBNear(modes[1][@"DowntimeHours"], 0),
            modes);
    [NSTimeZone setDefaultTimeZone:zone];
}

/* The migration's review (docs/CSDP.md, A unit that is an asset): two
   Golfs of one product, their oil every 15,000 and 20,000 km, two plan
   tasks the migration said conflicted, each followed by one; the second
   taken off the plan, the Golf's own; then the first. */
static void LBMigrationReview(void) {
    LBWorld *world = LBNewWorld();
    Vehicle *other = LBVehicle(world, 2, @"Other Golf");
    StockItem *golfs = world.golf.stockUnit.stockItem;
    LBCheck(@"two Golfs of one product, before it had a plan", LBSave(world.context, @"the other Golf") && golfs
                && other.stockUnit.stockItem == golfs,
            other.stockUnit.stockItem.itemName);
    Schedule *mine = LBOilSchedule(world, 10);
    Schedule *theirs = LBOilSchedule(world, 11);
    theirs.vehicle = other;
    theirs.intervalQuantity = LBNumber(@"20000");
    PlanTask *at15 = LBPlanTask(world, golfs, 12, @"Oil change", nil, @"15000", 12);
    PlanTask *at20 = LBPlanTask(world, golfs, 13, @"Oil change", nil, @"20000", 12);
    at15.note = @"From the logbook before plans: at other intervals for Other Golf every 20000 km or 12 months. Review the plan.";
    at20.note = @"From the logbook before plans: at other intervals for Golf every 15000 km or 12 months. Review the plan.";
    mine.planTask = at15;
    theirs.planTask = at20;
    world.anna.isToReviewTheMigration = YES;
    LBCheck(@"as the migration leaves them: each following its own, both said to conflict; Anna to review", LBSave(world.context, @"migrated")
                && golfs.planTasks.count == 2 && at15.schedules.count == 1 && at20.schedules.count == 1,
            LBRefusedSave(world.context));

    [theirs lb_takeOffPlan];
    LBCheck(@"the other Golf's taken off the plan: saved, its own; its plan task gone, the other's no longer said to conflict",
            LBSave(world.context, @"taken off") && !theirs.planTask && !theirs.endedOn && !at20.managedObjectContext
                && golfs.planTasks.count == 1 && !at15.note && at15.schedules.count == 1,
            [NSString stringWithFormat:@"%@ %@ %lu", theirs.planTask, at15.note, (unsigned long)golfs.planTasks.count]);
    LBCheck(@"its schedule as it was: 20000 km, going on", LBIs(theirs.intervalQuantity, @"20000") && !theirs.endedOn, LBDue(theirs.lb_openReminder));

    Vehicle *third = LBVehicle(world, 3, @"Third Golf");
    BOOL added = LBSave(world.context, @"a third Golf");
    NSArray *thirds = [third.records.allObjects filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id record, NSDictionary *b) {
        return [record isKindOfClass:[Schedule class]];
    }]];
    LBCheck(@"a Golf added after follows the plan left: oil every 15000 km, once", added && LBFollowing(third, at15)
                && LBIs(LBFollowing(third, at15).intervalQuantity, @"15000") && thirds.count == 1,
            @(thirds.count));
    [mine lb_takeOffPlan];
    LBCheck(@"the Golf's own taken off too: the plan task still followed by the third, kept", LBSave(world.context, @"taken off again")
                && !mine.planTask && at15.managedObjectContext && at15.schedules.count == 1,
            @(at15.schedules.count));
    [theirs lb_takeOffPlan];
    LBCheck(@"one following no plan: nothing done", !world.context.hasChanges, nil);

    world.anna.isToReviewTheMigration = NO;
    LBCheck(@"reviewed: saved", LBSave(world.context, @"reviewed") && !world.anna.isToReviewTheMigration, nil);
}

/* An asset bought (a purchase received, put in service), then a plan for
   its product: saved. */
static void LBPlanOfABoughtAsset(void) {
    LBWorld *world = LBNewWorld();
    NSError *error = nil;
    Asset *bought = LBMakeAsset([Asset class], world.anna, @"Honda", @"EU22i", @"EAJJ-1", LBMoment(@"2026-11-01"),
                                LBNumber(@"1099"), @"EUR", @"Power Shop", &error);
    bought.id = LBID(2);
    bought.vehicleName = @"Generator";
    bought.meterUnit = LBUnit(@"h", world.context);
    LBCheck(@"a generator bought from a shop", bought && LBSave(world.context, @"bought"), error ?: LBRefusedSave(world.context));
    bought.purchaseMileageQuantity = LBNumber(@"12");
    bought.purchaseMileageDistanceUnit = bought.meterUnit;
    LBCheck(@"acquired at 12 h", LBSave(world.context, @"its reading"), LBRefusedSave(world.context));
    PlanTask *oil = LBPlanTask(world, bought.stockUnit.stockItem, 3, @"Oil change", nil, nil, 12);
    PlanTask *plugs = LBPlanTask(world, bought.stockUnit.stockItem, 4, @"Spark plug", nil, nil, 0);
    plugs.intervalQuantity = LBNumber(@"50");
    plugs.intervalDistanceUnit = bought.meterUnit;
    BOOL saved = LBSave(world.context, @"the plan");
    LBCheck(@"its product's plan added: saved; the spark plug, every 50 h and never read since, due at 12 + 50 = 62 h",
            saved && LBFollowing(bought, oil) && LBIs(LBFollowing(bought, plugs).lb_openReminder.dueMileageQuantity, @"62"),
            saved ? LBDue(LBFollowing(bought, plugs).lb_openReminder) : LBRefusedSave(world.context));
}

/* A unit saved again from elsewhere, as a sync saves what it reads of the
   reference data: the same values, then another; the events read in it
   keep it, read afresh from the store. */
static void LBUnitSavedKeepsItsEvents(void) {
    LBWorld *world = LBNewWorld();
    MeterReading *reading = LBReading(world, 2, @"2025-01-10 09:00", @"80000");
    LBSave(world.context, @"a reading in km");
    NSUUID *readingID = reading.id;
    NSPersistentStoreCoordinator *coordinator = world.context.persistentStoreCoordinator;
    for (NSString *factor in @[ @"1", @"1.0" ]) {
        NSManagedObjectContext *other = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
        other.persistentStoreCoordinator = coordinator;
        DistanceUnit *km = LBUnit(@"km", other);
        km.factor = [NSDecimalNumber decimalNumberWithString:factor];
        km.dimension = [factor isEqualToString:@"1"] ? @"distance" : km.dimension;
        NSError *error = nil;
        LBCheck([NSString stringWithFormat:@"km saved again elsewhere (factor %@)", factor], [other save:&error], error);
        NSManagedObjectContext *afresh = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
        afresh.persistentStoreCoordinator = coordinator;
        MeterReading *read = LBFetchID([MeterReading class], readingID, afresh);
        LBCheck([NSString stringWithFormat:@"the reading still in km, read afresh (factor %@)", factor],
                [read.mileageDistanceUnit.code isEqualToString:@"km"] && [read.mileageQuantity isEqual:LBNumber(@"80000")],
                [NSString stringWithFormat:@"%@ %@", read.mileageQuantity, read.mileageDistanceUnit.code]);
    }
}

/* The local store's way with a sync (LBLocalStore): the sync saves from a
   context of its own; the app's context then reads each of its objects
   again, keeping its own changes (refreshObject:mergeChanges:YES). A unit
   whose events the app's context had read, an event of it the sync
   brought, the unit then saved by the sync: the event keeps its unit, where
   the app works and read afresh. */
static void LBRefreshAll(NSManagedObjectContext *context) {
    for (NSManagedObject *object in context.registeredObjects.allObjects) [context refreshObject:object mergeChanges:YES];
}

static void LBUnitMergedKeepsItsEvents(void) {
    LBWorld *world = LBNewWorld();
    NSManagedObjectContext *app = world.context;
    app.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
    NSPersistentStoreCoordinator *coordinator = app.persistentStoreCoordinator;
    LBReading(world, 2, @"2025-01-10 09:00", @"80000");
    LBSave(app, @"a reading in km");
    NSUInteger before = world.km.eventsAsMileageDistanceUnit.count;
    /* The sync brings another reading in km. */
    NSManagedObjectContext *sync = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    sync.persistentStoreCoordinator = coordinator;
    sync.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
    MeterReading *brought = LBInsert([MeterReading class], sync);
    brought.id = LBID(3);
    brought.vehicle = LBFetchID([Vehicle class], world.golf.id, sync);
    brought.enteredBy = LBFetchKey([User class], NSStringFromSelector(@selector(email)), @"anna@example.org", sync);
    brought.driver = brought.enteredBy;
    brought.timestamp = LBMoment(@"2025-01-11 09:00");
    brought.mileageQuantity = LBNumber(@"80100");
    brought.mileageDistanceUnit = LBUnit(@"km", sync);
    NSError *error = nil;
    LBCheck(@"another reading in km, saved by the sync", [sync save:&error], error);
    LBRefreshAll(app);
    MeterReading *here = LBFetchID([MeterReading class], LBID(3), app);
    LBCheck(@"the app has it, in km", [here.mileageDistanceUnit.code isEqualToString:@"km"], here.mileageDistanceUnit.code);
    /* Read again from the store, as the app reads what it shows. */
    [app refreshObject:here mergeChanges:NO];
    LBCheck(@"read again from the store: in km", [here.mileageDistanceUnit.code isEqualToString:@"km"], here.mileageDistanceUnit.code ?: @"(none)");
    /* The sync saves the unit again, as it read it from the server. */
    DistanceUnit *km = LBUnit(@"km", sync);
    km.factor = [NSDecimalNumber decimalNumberWithString:@"1.0"];
    km.dimension = @"distance";
    LBCheck(@"the unit saved again by the sync", [sync save:&error], error);
    LBRefreshAll(app);
    MeterReading *again = LBFetchID([MeterReading class], LBID(3), app);
    [app refreshObject:again mergeChanges:NO];
    LBCheck(@"after the unit's save: read again from the store, still in km", [again.mileageDistanceUnit.code isEqualToString:@"km"],
            again.mileageDistanceUnit.code ?: @"(none)");
    LBCheck(@"the reading still in km where the app works",
            [here.mileageDistanceUnit.code isEqualToString:@"km"] && !here.hasChanges,
            [NSString stringWithFormat:@"%@, changed %d (the unit had %lu events)", here.mileageDistanceUnit.code, here.hasChanges, (unsigned long)before]);
    LBSave(app, @"the app's context saved after");
    NSManagedObjectContext *afresh = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    afresh.persistentStoreCoordinator = coordinator;
    MeterReading *read = LBFetchID([MeterReading class], LBID(3), afresh);
    LBCheck(@"and read afresh", [read.mileageDistanceUnit.code isEqualToString:@"km"], read.mileageDistanceUnit.code);
}

/* An event's unit set to the unit it has (as a form's pop-up sets what it
   shows), saved: nothing of the event or its unit is left changed; so a
   reading a sync then brings is among the unit's events, read again, and
   keeps its unit. (FreeCoreData kept, unsaved, the unit's events as they
   were then: what a refresh keeps over the store's.) */
static void LBUnitSetAgainChangesNothing(void) {
    LBWorld *world = LBNewWorld();
    NSManagedObjectContext *app = world.context;
    app.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
    MeterReading *reading = LBReading(world, 2, @"2025-01-10 09:00", @"80000");
    LBSave(app, @"a reading in km");
    reading.mileageDistanceUnit = world.km;
    LBSave(app, @"its unit set to the one it has, saved");
    LBCheck(@"saved: nothing of the reading or its unit left changed", !world.km.hasChanges && !reading.hasChanges && !app.hasChanges,
            [NSString stringWithFormat:@"km changed %@ (%d), the reading %@", world.km.changedValues.allKeys, world.km.hasChanges, reading.changedValues.allKeys]);
    NSManagedObjectContext *sync = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    sync.persistentStoreCoordinator = app.persistentStoreCoordinator;
    sync.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
    MeterReading *brought = LBInsert([MeterReading class], sync);
    brought.id = LBID(3);
    brought.vehicle = LBFetchID([Vehicle class], world.golf.id, sync);
    brought.enteredBy = LBFetchKey([User class], NSStringFromSelector(@selector(email)), @"anna@example.org", sync);
    brought.driver = brought.enteredBy;
    brought.timestamp = LBMoment(@"2025-01-11 09:00");
    brought.mileageQuantity = LBNumber(@"80100");
    brought.mileageDistanceUnit = LBUnit(@"km", sync);
    NSError *error = nil;
    LBCheck(@"a reading in km brought by a sync", [sync save:&error], error);
    LBRefreshAll(app);
    MeterReading *here = LBFetchID([MeterReading class], LBID(3), app);
    LBCheck(@"the app's km, read again, has it", [world.km.eventsAsMileageDistanceUnit containsObject:here],
            [NSString stringWithFormat:@"%lu events", (unsigned long)world.km.eventsAsMileageDistanceUnit.count]);
    [app refreshObject:here mergeChanges:NO];
    LBCheck(@"and the reading, read again, its unit", [here.mileageDistanceUnit.code isEqualToString:@"km"], here.mileageDistanceUnit.code ?: @"(none)");
}

@interface LBProceduresTests : LBTestCase
@end

/* The lists' objects: each says why it stays, a checklist and a question
   removed with their parts, questions and options added at the end. */
static void LBListsKept(void) {
    LBWorld *world = LBNewWorld();
    NSManagedObjectContext *context = world.context;
    LBCheck(@"a saved kind of expense stays", world.parking.lb_whyKept != nil, nil);
    ExpenseKind *tolls = [ExpenseKind lb_newNamed:@"Tolls" inContext:context];
    LBCheck(@"a new one, unused, may go", tolls.lb_whyKept == nil && [tolls.name isEqualToString:@"Tolls"], tolls.lb_whyKept);
    Checklist *check = [Checklist lb_newNamed:@"Before a trip" of:world.anna inContext:context];
    Question *lights = [check lb_addQuestion:@"Lights work?"];
    Question *tyres = [check lb_addQuestion:@"Tyres?"];
    tyres.answerKind = LBAnyOf;
    Option *worn = [tyres lb_addOption:@"Worn"];
    Option *flat = [tyres lb_addOption:@"Flat"];
    LBCheck(@"questions and options at the end, yes or no at first",
            lights.position == 1 && tyres.position == 2 && worn.position == 1 && flat.position == 2 && [lights.answerKind isEqualToString:LBYesOrNo]
                && check.user == world.anna,
            [NSString stringWithFormat:@"%d %d %d %d %@", lights.position, tyres.position, worn.position, flat.position, lights.answerKind]);
    [lights lb_swapPlacesWith:tyres];
    LBCheck(@"two questions swapped", lights.position == 2 && tyres.position == 1, nil);
    Inspection *looked = LBInsert([Inspection class], context);
    looked.checklist = check;
    Answer *seen = LBInsert([Answer class], context);
    seen.inspection = looked;
    seen.question = tyres;
    [seen addOptionsObject:worn];
    LBCheck(@"answered, chosen, gone through: each stays", tyres.lb_whyKept && worn.lb_whyKept && check.lb_whyKept && !flat.lb_whyKept && !lights.lb_whyKept,
            nil);
    [context deleteObject:seen];
    [context deleteObject:looked];
    [context processPendingChanges];
    LBCheck(@"none of it used: the checklist may go", check.lb_whyKept == nil, check.lb_whyKept);
    [check lb_remove];
    [context processPendingChanges];
    NSArray *parts = @[ check, lights, tyres, worn, flat ];
    LBCheck(@"removed with its questions and their options", [[parts filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"managedObjectContext != nil"]] count] == 0,
            [parts valueForKey:@"managedObjectContext"]);
}

@implementation LBProceduresTests

- (void)testNames {
    LBNames();
}

- (void)testDeterminism {
    LBDeterminism();
}

- (void)testStart {
    LBStart();
}

- (void)testComplete {
    LBComplete();
}

- (void)testAutomatic {
    LBAutomatic();
}

- (void)testEarliestWins {
    LBEarliestWins();
}

- (void)testNoMileage {
    LBNoMileage();
}

- (void)testOrders {
    LBOrders();
}

- (void)testMoveCancelDiscard {
    LBMoveCancelDiscard();
}

- (void)testContinue {
    LBContinue();
}

- (void)testPlanning {
    LBPlanning();
}

- (void)testTimeZones {
    LBTimeZones();
}

- (void)testKindsAndComponents {
    LBKindsAndComponents();
}

- (void)testFuelAndHierarchy {
    LBFuelAndHierarchy();
}

- (void)testPlans {
    LBPlans();
}

- (void)testClasses {
    LBClasses();
}

- (void)testFailuresAndDowntime {
    LBFailuresAndDowntime();
}

- (void)testWorkOrders {
    LBWorkOrders();
}

- (void)testWorkDecided {
    LBWorkDecided();
}

- (void)testConditionBased {
    LBConditionBased();
}

- (void)testMaintenanceIndicators {
    LBMaintenanceIndicators();
}

- (void)testMigrationReview {
    LBMigrationReview();
}

- (void)testPlanOfABoughtAsset {
    LBPlanOfABoughtAsset();
}

- (void)testUnitSavedKeepsItsEvents {
    LBUnitSavedKeepsItsEvents();
}

- (void)testUnitMergedKeepsItsEvents {
    LBUnitMergedKeepsItsEvents();
}





- (void)testUnitSetAgainChangesNothing {
    LBUnitSetAgainChangesNothing();
}

- (void)testListsKept {
    LBListsKept();
}

@end
