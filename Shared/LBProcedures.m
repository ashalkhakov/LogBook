#import "LBProcedures.h"
#import "VehicleDriver+CoreDataClass.h"
#import "Attachment+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "Answer+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import <ORMRuntime/ORMValidator.h>
#import "LogbookValidation.h"
#import "Vehicle+CoreDataClass.h"
#import "Service+CoreDataClass.h"
#import "ServiceItem+CoreDataClass.h"
#import "Expense+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "ComponentChange+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"
#import "StockItem+CoreDataClass.h"
#import "Category+CoreDataClass.h"
#import "Move+CoreDataClass.h"
#import "Location+CoreDataClass.h"
#import "Trip+CoreDataClass.h"
#import "PlanTask+CoreDataClass.h"
#import "WorkRequest+CoreDataClass.h"
#import "Option+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import "Answer+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "Labour+CoreDataClass.h"
#import "Asset+CoreDataClass.h"
#import "DistanceUnit+CoreDataClass.h"
#import "Attachment+CoreDataClass.h"
#import "Failure+CoreDataClass.h"
#import "Document+CoreDataClass.h"
#import "TyreSet+CoreDataClass.h"
#import "Income+CoreDataClass.h"
#import "MeterReading+CoreDataClass.h"
#import "TyreChange+CoreDataClass.h"
#import "FillUp+CoreDataClass.h"
#include <stdlib.h>
#include <string.h>

NSErrorDomain const LBProceduresErrorDomain = @"LBProceduresErrorDomain";
NSString * const LBNextRemindersErrorKey = @"LBNextReminders";

#pragma mark Names, days and distances

/* SHA-1 (FIPS 180-4), for name-based UUIDs: Foundation has none of its own
   on every platform. */
static void LBSHA1(const uint8_t *data, size_t length, uint8_t digest[20]) {
    uint32_t h[5] = { 0x67452301, 0xEFCDAB89, 0x98BADCFE, 0x10325476, 0xC3D2E1F0 };
    size_t total = ((length + 8) / 64 + 1) * 64;
    uint8_t *message = calloc(total, 1);
    memcpy(message, data, length);
    message[length] = 0x80;
    uint64_t bits = (uint64_t)length * 8;
    for (int i = 0; i < 8; i++) message[total - 1 - i] = (uint8_t)(bits >> (8 * i));
    for (size_t chunk = 0; chunk < total; chunk += 64) {
        uint32_t w[80];
        for (int i = 0; i < 16; i++) {
            const uint8_t *p = message + chunk + 4 * i;
            w[i] = (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | (uint32_t)p[3];
        }
        for (int i = 16; i < 80; i++) {
            uint32_t x = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16];
            w[i] = x << 1 | x >> 31;
        }
        uint32_t a = h[0], b = h[1], c = h[2], d = h[3], e = h[4];
        for (int i = 0; i < 80; i++) {
            uint32_t f, k;
            if (i < 20) {
                f = (b & c) | (~b & d);
                k = 0x5A827999;
            } else if (i < 40) {
                f = b ^ c ^ d;
                k = 0x6ED9EBA1;
            } else if (i < 60) {
                f = (b & c) | (b & d) | (c & d);
                k = 0x8F1BBCDC;
            } else {
                f = b ^ c ^ d;
                k = 0xCA62C1D6;
            }
            uint32_t t = (a << 5 | a >> 27) + f + e + k + w[i];
            e = d;
            d = c;
            c = b << 30 | b >> 2;
            b = a;
            a = t;
        }
        h[0] += a;
        h[1] += b;
        h[2] += c;
        h[3] += d;
        h[4] += e;
    }
    free(message);
    for (int i = 0; i < 5; i++) {
        digest[4 * i] = (uint8_t)(h[i] >> 24);
        digest[4 * i + 1] = (uint8_t)(h[i] >> 16);
        digest[4 * i + 2] = (uint8_t)(h[i] >> 8);
        digest[4 * i + 3] = (uint8_t)h[i];
    }
}

NSString * const LBWorkDraft = @"Draft";
NSString * const LBWorkPlanned = @"Planned";
NSString * const LBWorkDone = @"Done";
NSString * const LBWorkClosed = @"Closed";
NSString * const LBWorkCancelled = @"Cancelled";
NSString * const LBPreventivePredetermined = @"Preventive, predetermined";
NSString * const LBCorrectiveDeferred = @"Corrective, deferred";
NSString * const LBCorrectiveImmediate = @"Corrective, immediate";

@implementation MaintenanceType (LBProcedures)

+ (MaintenanceType *)lb_named:(NSString *)name inContext:(NSManagedObjectContext *)context {
    if (!context || !name) return nil;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([MaintenanceType class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"name == %@", name];
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

+ (NSArray<MaintenanceType *> *)lb_allInContext:(NSManagedObjectContext *)context {
    if (!context) return @[];
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([MaintenanceType class])];
    fetch.sortDescriptors = @[ [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES] ];
    return [context executeFetchRequest:fetch error:NULL] ?: @[];
}

+ (MaintenanceType *)lb_defaultInContext:(NSManagedObjectContext *)context {
    return [self lb_named:LBCorrectiveDeferred inContext:context];
}

@end

@implementation NSManagedObject (LBFinding)

+ (NSArray *)lb_where:(NSPredicate *)predicate sortedBy:(NSArray<NSSortDescriptor *> *)order inContext:(NSManagedObjectContext *)context
                error:(NSError **)error {
    if (!context) return @[];
    NSFetchRequest *request = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(self)];
    request.predicate = predicate;
    request.shouldRefreshRefetchedObjects = YES;
    NSArray *found = [context executeFetchRequest:request error:error];
    if (!found) return nil;
    found = [found filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"isDeleted == NO"]];
    return order.count ? [found sortedArrayUsingDescriptors:order] : found;
}

+ (instancetype)lb_withID:(id)identifier inContext:(NSManagedObjectContext *)context {
    NSUUID *uuid = [identifier isKindOfClass:[NSUUID class]] ? identifier
                 : [identifier isKindOfClass:[NSString class]] ? [[NSUUID alloc] initWithUUIDString:identifier] : nil;
    if (!uuid || !context) return nil;
    for (NSManagedObject *object in context.insertedObjects) {
        if ([object isKindOfClass:self] && [[object valueForKey:@"id"] isEqual:uuid]) return object;
    }
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(self)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"id == %@", uuid];
    fetch.fetchLimit = 1;
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

+ (instancetype)lb_withCode:(id)code inContext:(NSManagedObjectContext *)context {
    if (!context || ![code isKindOfClass:[NSString class]] || ![code length]) return nil;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass(self)];
    fetch.predicate = [NSPredicate predicateWithFormat:@"code == %@", code];
    fetch.fetchLimit = 1;
    return [[context executeFetchRequest:fetch error:NULL] firstObject];
}

@end

@implementation User (LBProcedures)

+ (User *)lb_withEmail:(NSString *)email inContext:(NSManagedObjectContext *)context {
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([User class])];
    fetch.predicate = [NSPredicate predicateWithFormat:@"%K ==[c] %@", NSStringFromSelector(@selector(email)), email];
    fetch.fetchLimit = 1;
    User *user = [[context executeFetchRequest:fetch error:NULL] firstObject];
    if (user) return user;
    user = (User *)[NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([User class]) inManagedObjectContext:context];
    user.email = email;
    return user;
}

- (DistanceUnit *)lb_distanceUnit {
    return self.distanceUnit ?: [DistanceUnit lb_withCode:@"km" inContext:self.managedObjectContext];
}

- (VolumeUnit *)lb_volumeUnit {
    return self.volumeUnit ?: [VolumeUnit lb_withCode:@"L" inContext:self.managedObjectContext];
}

- (NSString *)lbCurrency {
    return self.currency.length ? self.currency : LBDeviceCurrency();
}

@end

NSDate *LBNow(void) {
    return [NSDate dateWithTimeIntervalSinceReferenceDate:floor([NSDate timeIntervalSinceReferenceDate])];
}

NSString *LBDeviceCurrency(void) {
    return [[NSLocale currentLocale] objectForKey:NSLocaleCurrencyCode] ?: @"EUR";
}

NSUUID *LBNamedUUID(NSString *name) {
    static const uint8_t namespace[16] = { 0x3d, 0xfa, 0xb3, 0x4a, 0x71, 0xf4, 0x53, 0x0a,
                                           0x98, 0xa1, 0x5e, 0x67, 0x11, 0xf5, 0x43, 0xa6 };
    NSData *text = [name dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableData *named = [NSMutableData dataWithBytes:namespace length:sizeof namespace];
    [named appendData:text];
    uint8_t digest[20];
    LBSHA1(named.bytes, named.length, digest);
    digest[6] = (uint8_t)((digest[6] & 0x0F) | 0x50);
    digest[8] = (uint8_t)((digest[8] & 0x3F) | 0x80);
    return [[NSUUID alloc] initWithUUIDBytes:digest];
}

/* An id as a name says it: lower case, as RFC 4122 writes one. */
static NSString *LBIDText(NSUUID *uuid) {
    return uuid.UUIDString.lowercaseString ?: @"";
}

static NSCalendar *LBUTCCalendar(void) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    return calendar;
}

NSDate *LBDay(NSDate *moment) {
    NSCalendar *calendar = LBUTCCalendar();
    NSDateComponents *parts = [calendar components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay fromDate:moment];
    return [calendar dateFromComponents:parts];
}

NSDate *LBDayIn(NSDate *moment, NSString *zone) {
    NSCalendar *there = LBUTCCalendar();
    NSTimeZone *named = zone.length ? [NSTimeZone timeZoneWithName:zone] : nil;
    if (named) there.timeZone = named;
    return [LBUTCCalendar() dateFromComponents:[there components:NSCalendarUnitYear | NSCalendarUnitMonth | NSCalendarUnitDay
                                                         fromDate:moment]];
}

NSDate *LBLocalDay(NSDate *moment) {
    return LBDayIn(moment, [NSTimeZone localTimeZone].name);
}

NSDecimalNumber *LBQuantityOf(id value) {
    if ([value isKindOfClass:[NSDecimalNumber class]]) return value;
    if ([value isKindOfClass:[NSNumber class]]) return [NSDecimalNumber decimalNumberWithDecimal:[value decimalValue]];
    if ([value isKindOfClass:[NSString class]]) {
        NSDecimalNumber *parsed = [NSDecimalNumber decimalNumberWithString:value locale:@{ NSLocaleDecimalSeparator: @"." }];
        return parsed == [NSDecimalNumber notANumber] ? nil : parsed;
    }
    return nil;
}

int32_t LBNextOf(id<NSFastEnumeration> objects, NSString *key) {
    int32_t highest = 0;
    for (id each in objects) highest = MAX(highest, [[each valueForKey:key] intValue]);
    return highest + 1;
}

NSDate *LBEarlier(NSDate *a, NSDate *b) {
    if (!a) return b;
    if (!b) return a;
    return [a compare:b] == NSOrderedDescending ? b : a;
}

NSDate *LBLater(NSDate *a, NSDate *b) {
    if (!a) return b;
    if (!b) return a;
    return [a compare:b] == NSOrderedDescending ? a : b;
}

NSDate *LBEventDay(Event *event) {
    return LBDayIn(event.timestamp, event.timeZone.length ? event.timeZone : event.vehicle.owner.timeZone);
}

NSDate *LBOwnerDay(Vehicle *vehicle, NSDate *moment) {
    return LBDayIn(moment, vehicle.owner.timeZone);
}

NSDate *LBAddMonths(NSDate *day, NSInteger months) {
    NSDateComponents *by = [[NSDateComponents alloc] init];
    by.month = months;
    return [LBUTCCalendar() dateByAddingComponents:by toDate:day options:0];
}

static BOOL LBSameDate(NSDate *a, NSDate *b) {
    return a == b || (a && b && [a isEqualToDate:b]);
}

static BOOL LBSameDistance(NSDecimalNumber *q1, DistanceUnit *u1, NSDecimalNumber *q2, DistanceUnit *u2) {
    if (!q1 || !q2) return !q1 && !q2 && u1 == u2;
    return u1 == u2 && [q1 compare:q2] == NSOrderedSame;
}

/* A quantity in one unit said in another: through what each is worth in
   kilometres, to the metre (Quantity is Decimal(15, 3)). */
static NSDecimalNumber *LBInUnit(NSDecimalNumber *quantity, DistanceUnit *from, DistanceUnit *to) {
    if (from == to || !from.factor || !to.factor || [from.factor compare:to.factor] == NSOrderedSame) return quantity;
    NSDecimalNumberHandler *metres = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain scale:3 raiseOnExactness:NO
                                                                                  raiseOnOverflow:NO raiseOnUnderflow:NO
                                                                               raiseOnDivideByZero:NO];
    return [[quantity decimalNumberByMultiplyingBy:from.factor] decimalNumberByDividingBy:to.factor withBehavior:metres];
}

NSError *LBRefusal(NSString *message) {
    return [NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorRefused
                           userInfo:@{ NSLocalizedDescriptionKey: message }];
}

BOOL LBFail(NSError **error, NSString *message) {
    if (error) *error = LBRefusal(message);
    return NO;
}

#pragma mark Order

/* Events by moment, then id: which came first, whatever order they were
   fetched in. */
static NSComparisonResult LBCompareEvents(Event *a, Event *b) {
    NSDate *at = a.timestamp ?: [NSDate distantPast], *bt = b.timestamp ?: [NSDate distantPast];
    NSComparisonResult order = [at compare:bt];
    return order != NSOrderedSame ? order : [LBIDText(a.id) compare:LBIDText(b.id)];
}

static NSInteger LBEventOrder(id a, id b, void *context) {
    return LBCompareEvents(a, b);
}

/* Reminders by when they were set, then id. */
static NSInteger LBReminderOrder(id a, id b, void *context) {
    Reminder *ra = a, *rb = b;
    NSDate *at = ra.setAt ?: [NSDate distantPast], *bt = rb.setAt ?: [NSDate distantPast];
    NSComparisonResult order = [at compare:bt];
    return order != NSOrderedSame ? order : [LBIDText(ra.id) compare:LBIDText(rb.id)];
}

/* Records (or anything with an id) by id. */
static NSInteger LBIDOrder(id a, id b, void *context) {
    return [LBIDText([(Record *)a id]) compare:LBIDText([(Record *)b id])];
}

#pragma mark What a vehicle had done

/* Whether the event does the work: a service with an item of the task, a
   component change fitting a unit of an item of the category the task is
   named as, an expense of the kind, an inspection through the checklist. */
static BOOL LBDoesWork(Event *event, NSString *task, ExpenseKind *kind, Checklist *checklist, StockItem *planItem) {
    if (task) {
        /* A component fitted does the work of the task named as its item's
           category: "Chain" every 3000 km, done when a chain is fitted; and
           of a plan's task of its own item (planItem, the product whose
           plan the schedule follows): a KMC X9 for the KMC X9's. */
        if ([event isKindOfClass:[ComponentChange class]]) {
            StockItem *item = ((ComponentChange *)event).stockUnit.stockItem;
            return [item.category.categoryName isEqualToString:task] || (planItem && item == planItem);
        }
        if (![event isKindOfClass:[Service class]]) return NO;
        for (ServiceItem *item in ((Service *)event).serviceItems) {
            if (!item.isDeleted && [item.task isEqualToString:task]) return YES;
        }
        return NO;
    }
    if (kind) return [event isKindOfClass:[Expense class]] && ((Expense *)event).expenseKind == kind;
    if (checklist) return [event isKindOfClass:[Inspection class]] && ((Inspection *)event).checklist == checklist;
    return NO;
}

/* The vehicle's events, as they are now. */
static NSArray<Event *> *LBEventsOf(Vehicle *vehicle) {
    NSMutableArray *events = [NSMutableArray array];
    for (Record *record in vehicle.records) {
        if ([record isKindOfClass:[Event class]] && !record.isDeleted && ((Event *)record).timestamp) {
            [events addObject:record];
        }
    }
    return events;
}

/* The vehicle's latest event at a distance, at or before the moment. */
static Event *LBLatestMetered(Vehicle *vehicle, NSDate *moment) {
    Event *latest = nil;
    for (Event *event in LBEventsOf(vehicle)) {
        if (!event.mileageQuantity || !event.mileageDistanceUnit || [event.timestamp compare:moment] == NSOrderedDescending) continue;
        if (!latest || LBCompareEvents(latest, event) == NSOrderedAscending) latest = event;
    }
    return latest;
}

/* Where a schedule's reminder counted from the day and distance is due:
   the day plus its months, where it recurs after some; the distance (else
   the vehicle's latest at the moment) plus its interval, in that distance's
   unit, where it recurs after one and a distance is known. */
static void LBDueAfter(Schedule *schedule, Vehicle *vehicle, NSDate *day, NSDecimalNumber *mileage, DistanceUnit *unit,
                       NSDate **dueDate, NSDecimalNumber **dueMileage, DistanceUnit **dueUnit) {
    *dueDate = schedule.duration > 0 ? LBAddMonths(day, schedule.duration) : nil;
    *dueMileage = nil;
    *dueUnit = nil;
    if (!schedule.intervalQuantity || !schedule.intervalDistanceUnit) return;
    if (!mileage || !unit) {
        Event *latest = LBLatestMetered(vehicle, day);
        mileage = latest.mileageQuantity;
        unit = latest.mileageDistanceUnit;
    }
    if (!mileage || !unit) return;
    *dueMileage = [mileage decimalNumberByAdding:LBInUnit(schedule.intervalQuantity, schedule.intervalDistanceUnit, unit)];
    *dueUnit = unit;
}

/* Where a schedule's reminder is counted from: the day; the distance,
   where the schedule recurs after one and a distance is known. */
static void LBCountFrom(Reminder *reminder, NSDate *day, NSDecimalNumber *mileage, DistanceUnit *unit) {
    BOOL byDistance = reminder.schedule.intervalQuantity && reminder.schedule.intervalDistanceUnit && mileage && unit;
    reminder.countedFromDate = day;
    reminder.countedFromMileageQuantity = byDistance ? mileage : nil;
    reminder.countedFromMileageDistanceUnit = byDistance ? unit : nil;
}

/* A reminder of the id, made; nil when the vehicle has one of it already
   (made by this procedure before). */
static Reminder *LBNewReminder(Vehicle *vehicle, NSUUID *uuid, NSManagedObjectContext *context) {
    for (Record *record in vehicle.records) {
        if (!record.isDeleted && [record.id isEqual:uuid]) return nil;
    }
    Reminder *reminder = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Reminder class])
                                                       inManagedObjectContext:context];
    reminder.id = uuid;
    reminder.vehicle = vehicle;
    return reminder;
}

/* Who carries out what an event does on its own: who entered it. */
static User *LBActorOf(Event *event) {
    return event.enteredBy ?: event.driver ?: event.vehicle.owner;
}

#pragma mark Events

@implementation Event (LBProcedures)

- (BOOL)lb_doesWorkOfReminder:(Reminder *)reminder {
    return LBDoesWork(self, reminder.lb_task, reminder.lb_expenseKind, reminder.lb_checklist, reminder.schedule.planTask.stockItem);
}

- (BOOL)lb_mayCloseReminder:(Reminder *)reminder {
    if (self.isDeleted || reminder.isDeleted || !self.vehicle || self.vehicle != reminder.vehicle || reminder.cancelDate) return NO;
    if (!self.timestamp || !reminder.setAt
        || [LBOwnerDay(reminder.vehicle, reminder.setAt) compare:LBEventDay(self)] == NSOrderedDescending) {
        return NO;
    }
    return [self lb_doesWorkOfReminder:reminder];
}

- (BOOL)lb_isBeforeEvent:(Event *)other {
    return LBCompareEvents(self, other) == NSOrderedAscending;
}

@end

#pragma mark Schedules

@implementation Schedule (LBProcedures)

- (Reminder *)lb_openReminder {
    NSArray *reminders = [self.reminders.allObjects sortedArrayUsingFunction:LBReminderOrder context:NULL];
    for (Reminder *reminder in reminders) {
        if (!reminder.isDeleted && reminder.lb_isOpen) return reminder;
    }
    return nil;
}

- (Event *)lb_lastDoneBy {
    Event *last = nil;
    for (Event *event in LBEventsOf(self.vehicle)) {
        if (!LBDoesWork(event, self.task, self.expenseKind, self.checklist, self.planTask.stockItem)) continue;
        if (!last || LBCompareEvents(last, event) == NSOrderedAscending) last = event;
    }
    return last;
}

- (Reminder *)lb_startFrom:(NSDate *)lastDone mileage:(NSDecimalNumber *)mileage unit:(DistanceUnit *)unit by:(User *)user at:(NSDate *)now
                     error:(NSError **)error {
    if (!self.vehicle || !self.id) {
        LBFail(error, @"The schedule is not of a vehicle yet");
        return nil;
    }
    if (self.lb_openReminder) {
        LBFail(error, @"The schedule has an open reminder already");
        return nil;
    }
    if ((mileage == nil) != (unit == nil)) {
        LBFail(error, @"A distance is a quantity and its unit");
        return nil;
    }
    /* Counted from the day given; else the day the work was last done,
       where it was; else today where the owner is. */
    NSDate *from = lastDone;
    NSDate *day = lastDone ? LBDay(lastDone) : nil;
    if (!from) {
        Event *last = self.lb_lastDoneBy;
        from = last.timestamp;
        day = last ? LBEventDay(last) : nil;
        if (last && !mileage && last.mileageQuantity && last.mileageDistanceUnit) {
            mileage = last.mileageQuantity;
            unit = last.mileageDistanceUnit;
        }
    }
    if (!from) {
        from = now;
        day = LBOwnerDay(self.vehicle, now);
    }
    if ((!mileage || !unit) && self.intervalQuantity && self.intervalDistanceUnit) {
        Event *latest = LBLatestMetered(self.vehicle, from);
        mileage = latest.mileageQuantity;
        unit = latest.mileageDistanceUnit;
        /* None read since: what it was acquired at. */
        if (!latest && self.vehicle.purchaseMileageQuantity && self.vehicle.purchaseMileageDistanceUnit) {
            mileage = self.vehicle.purchaseMileageQuantity;
            unit = self.vehicle.purchaseMileageDistanceUnit;
        }
    }
    NSDate *dueDate;
    NSDecimalNumber *dueMileage;
    DistanceUnit *dueUnit;
    LBDueAfter(self, self.vehicle, day, mileage, unit, &dueDate, &dueMileage, &dueUnit);
    if (!dueDate && !dueMileage) {
        LBFail(error, @"There is no distance to count the schedule from: say the distance it was last done at");
        return nil;
    }
    NSUInteger before = 0;
    for (Reminder *reminder in self.reminders) {
        if (!reminder.isDeleted) before++;
    }
    NSString *name = [@"start of " stringByAppendingString:LBIDText(self.id)];
    if (before) name = [name stringByAppendingFormat:@" after %lu", (unsigned long)before];
    Reminder *first = LBNewReminder(self.vehicle, LBNamedUUID(name), self.managedObjectContext);
    if (!first) {
        LBFail(error, @"The schedule was started so already");
        return nil;
    }
    first.schedule = self;
    first.enteredBy = user;
    first.setAt = now;
    first.dueDate = dueDate;
    first.dueMileageQuantity = dueMileage;
    first.dueMileageDistanceUnit = dueUnit;
    LBCountFrom(first, day, mileage, unit);
    return first;
}

- (Schedule *)lb_continueWithTask:(NSString *)task expenseKind:(ExpenseKind *)expenseKind checklist:(Checklist *)checklist
                         interval:(NSDecimalNumber *)interval unit:(DistanceUnit *)unit months:(int32_t)months note:(NSString *)note
                               by:(User *)user at:(NSDate *)now cancelled:(Reminder **)cancelled error:(NSError **)error {
    if (cancelled) *cancelled = nil;
    if (!self.vehicle || !self.id) {
        LBFail(error, @"The schedule is not of a vehicle yet");
        return nil;
    }
    if (self.continuation && !self.continuation.isDeleted) {
        LBFail(error, @"The schedule was changed already: change the one it goes on in");
        return nil;
    }
    if (self.endedOn) {
        LBFail(error, @"The schedule has ended: its plan is no longer followed");
        return nil;
    }
    if (self.planTask && !self.planTask.isDeleted) {
        LBFail(error, [NSString stringWithFormat:@"The schedule follows the maker's plan of %@: change the plan in Stock, or add a schedule "
                                                 @"of your own",
                                                 self.planTask.stockItem.itemName ?: @"its product"]);
        return nil;
    }
    NSString *named = [task stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    task = named.length ? named : nil;
    if ((task ? 1 : 0) + (expenseKind ? 1 : 0) + (checklist ? 1 : 0) != 1) {
        LBFail(error, @"A schedule is for a task, a kind of expense or a checklist: one of them");
        return nil;
    }
    if ((interval == nil) != (unit == nil)) {
        LBFail(error, @"A distance is a quantity and its unit");
        return nil;
    }
    if (!interval && months < 1) {
        LBFail(error, @"A schedule recurs every so far, every so many months, or both");
        return nil;
    }
    NSUUID *uuid = LBNamedUUID([@"continuation of " stringByAppendingString:LBIDText(self.id)]);
    for (Record *record in self.vehicle.records) {
        if (!record.isDeleted && [record.id isEqual:uuid]) {
            LBFail(error, @"The schedule was changed so already");
            return nil;
        }
    }
    Schedule *next = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Schedule class])
                                                   inManagedObjectContext:self.managedObjectContext];
    next.id = uuid;
    next.vehicle = self.vehicle;
    next.enteredBy = user;
    next.task = task;
    next.expenseKind = expenseKind;
    next.checklist = checklist;
    next.intervalQuantity = interval;
    next.intervalDistanceUnit = unit;
    if (months > 0) next.duration = months;
    next.note = note.length ? note : nil;
    next.continued = self;

    Reminder *open = self.lb_openReminder;
    if (open && !open.lb_isTouched) {
        /* The same reminder, planned by the new rule from where it is
           counted from. */
        NSDate *from = open.countedFromDate ?: LBOwnerDay(self.vehicle, open.setAt);
        NSDecimalNumber *mileage = open.countedFromMileageQuantity;
        DistanceUnit *mileageUnit = open.countedFromMileageDistanceUnit;
        if ((!mileage || !mileageUnit) && interval) {
            Event *latest = LBLatestMetered(self.vehicle, from);
            mileage = latest.mileageQuantity;
            mileageUnit = latest.mileageDistanceUnit;
        }
        NSDate *dueDate;
        NSDecimalNumber *dueMileage;
        DistanceUnit *dueUnit;
        LBDueAfter(next, self.vehicle, from, mileage, mileageUnit, &dueDate, &dueMileage, &dueUnit);
        if (!dueDate && !dueMileage) {
            [self.managedObjectContext deleteObject:next];
            LBFail(error, @"There is no distance to count the schedule from: say a distance it recurs after with months, or start it anew");
            return nil;
        }
        open.schedule = next;
        open.dueDate = dueDate;
        open.dueMileageQuantity = dueMileage;
        open.dueMileageDistanceUnit = dueUnit;
        LBCountFrom(open, from, mileage, mileageUnit);
        return next;
    }
    NSDate *from = nil;
    NSDecimalNumber *mileage = nil;
    DistanceUnit *mileageUnit = nil;
    if (open) {
        /* Touched: what the owner decided was for the old rule. */
        open.cancelDate = LBOwnerDay(self.vehicle, now);
        if (cancelled) *cancelled = open;
        from = open.countedFromDate;
        mileage = open.countedFromMileageQuantity;
        mileageUnit = open.countedFromMileageDistanceUnit;
    }
    if (![next lb_startFrom:from mileage:mileage unit:mileageUnit by:user at:now error:error]) {
        if (open) open.cancelDate = nil;
        if (cancelled) *cancelled = nil;
        [self.managedObjectContext deleteObject:next];
        return nil;
    }
    return next;
}

@end

#pragma mark Reminders

/* What closing a schedule's reminder by the event makes due next: the day
   plus its months; the event's distance plus its interval, in the event's
   unit. NO, and nothing is made, for a schedule that recurs after a
   distance and an event at none. */
static BOOL LBNextDue(Schedule *schedule, Event *event, NSDate **dueDate, NSDecimalNumber **dueMileage, DistanceUnit **dueUnit) {
    *dueDate = schedule.duration > 0 ? LBAddMonths(LBEventDay(event), schedule.duration) : nil;
    *dueMileage = nil;
    *dueUnit = nil;
    if (schedule.intervalQuantity && schedule.intervalDistanceUnit) {
        if (!event.mileageQuantity || !event.mileageDistanceUnit) return NO;
        *dueMileage = [event.mileageQuantity
            decimalNumberByAdding:LBInUnit(schedule.intervalQuantity, schedule.intervalDistanceUnit, event.mileageDistanceUnit)];
        *dueUnit = event.mileageDistanceUnit;
    }
    return *dueDate || *dueMileage;
}

static NSUUID *LBNextIDOf(NSUUID *uuid) {
    return uuid ? LBNamedUUID([@"next of " stringByAppendingString:LBIDText(uuid)]) : nil;
}

/* Whether the reminder is done as the event would do it (nil: open). */
static BOOL LBDoneAsBy(Reminder *reminder, Event *event) {
    if (!event) return !reminder.doneAt && !reminder.event;
    NSDecimalNumber *mileage = event.mileageDistanceUnit ? event.mileageQuantity : nil;
    return reminder.event == event && LBSameDate(reminder.doneAt, event.timestamp)
        && LBSameDistance(reminder.doneMileageQuantity, reminder.doneMileageDistanceUnit, mileage, mileage ? event.mileageDistanceUnit : nil);
}

static void LBDoneBy(Reminder *reminder, Event *event) {
    BOOL measured = event.mileageQuantity && event.mileageDistanceUnit;
    reminder.event = event;
    reminder.doneAt = event.timestamp;
    reminder.doneMileageQuantity = measured ? event.mileageQuantity : nil;
    reminder.doneMileageDistanceUnit = measured ? event.mileageDistanceUnit : nil;
}

@implementation Reminder (LBProcedures)

- (BOOL)lb_isOpen {
    return !self.doneAt && !self.cancelDate;
}

- (NSString *)lb_task {
    return self.schedule ? self.schedule.task : self.task;
}

- (ExpenseKind *)lb_expenseKind {
    return self.schedule ? self.schedule.expenseKind : self.expenseKind;
}

- (Checklist *)lb_checklist {
    return self.schedule ? self.schedule.checklist : self.checklist;
}

- (Reminder *)lb_nextReminder {
    NSUUID *next = LBNextIDOf(self.id);
    if (!next || !self.schedule) return nil;
    for (Reminder *reminder in self.schedule.reminders) {
        if (!reminder.isDeleted && [reminder.id isEqual:next]) return reminder;
    }
    return nil;
}

- (BOOL)lb_isTouched {
    for (Rescheduling *moved in self.reschedulings) {
        if (!moved.isDeleted) return YES;
    }
    for (Attachment *attached in self.attachments) {
        if (!attached.isDeleted) return YES;
    }
    return self.note.length || self.cancelDate || (self.replaced && !self.replaced.isDeleted)
        || (self.replacement && !self.replacement.isDeleted);
}

- (BOOL)lb_completeByEvent:(Event *)event next:(Reminder **)next error:(NSError **)error {
    if (next) *next = nil;
    if (self.doneAt) return LBFail(error, @"The reminder is done already");
    if (self.cancelDate) return LBFail(error, @"A cancelled reminder is not done");
    if (!event) return LBFail(error, @"A reminder is done by an event: say which");
    if (![event lb_mayCloseReminder:self]) {
        return LBFail(error, @"That event does not do the reminder's work, of its vehicle, on or after the day it was set");
    }
    if (![self.managedObjectContext lb_settleVehicles:[NSSet setWithObject:self.vehicle] without:nil force:NO error:error]) return NO;
    if (!self.event) return LBFail(error, @"The reminder is not closed by that event: an earlier one of its schedule is open");
    if (next) *next = self.lb_nextReminder;
    return YES;
}

- (Rescheduling *)lb_rescheduleToDate:(NSDate *)date mileage:(NSDecimalNumber *)mileage unit:(DistanceUnit *)unit note:(NSString *)note
                                   by:(User *)user at:(NSDate *)now error:(NSError **)error {
    if (!self.lb_isOpen) {
        LBFail(error, @"Only an open reminder is moved");
        return nil;
    }
    if (!self.id) {
        LBFail(error, @"The reminder has no id yet");
        return nil;
    }
    if (mileage && !unit) unit = self.dueMileageDistanceUnit;
    if ((mileage == nil) != (unit == nil)) {
        LBFail(error, @"A distance is a quantity and its unit");
        return nil;
    }
    NSDate *day = date ? LBDay(date) : nil;
    BOOL dateMoves = day && !LBSameDate(day, self.dueDate);
    BOOL mileageMoves = mileage && !LBSameDistance(mileage, unit, self.dueMileageQuantity, self.dueMileageDistanceUnit);
    if (!dateMoves && !mileageMoves) {
        LBFail(error, @"The reminder is due there already");
        return nil;
    }
    NSUInteger before = 0;
    for (Rescheduling *moved in self.reschedulings) {
        if (!moved.isDeleted) before++;
    }
    Rescheduling *move = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Rescheduling class])
                                                       inManagedObjectContext:self.managedObjectContext];
    move.id = LBNamedUUID([NSString stringWithFormat:@"%@ rescheduled %lu", LBIDText(self.id), (unsigned long)before + 1]);
    move.reminder = self;
    move.madeAt = now;
    move.madeBy = user;
    move.note = note.length ? note : nil;
    if (dateMoves) move.fromDate = self.dueDate;
    if (mileageMoves) {
        move.fromMileageQuantity = self.dueMileageQuantity;
        move.fromMileageDistanceUnit = self.dueMileageDistanceUnit;
    }
    /* Due on a day, or at a distance, where it was due at none: what it was
       due at, the other, is what it moved from. */
    if (!move.fromDate && !move.fromMileageQuantity) {
        move.fromDate = self.dueDate;
        move.fromMileageQuantity = self.dueMileageQuantity;
        move.fromMileageDistanceUnit = self.dueMileageDistanceUnit;
    }
    if (dateMoves) self.dueDate = day;
    if (mileageMoves) {
        self.dueMileageQuantity = mileage;
        self.dueMileageDistanceUnit = unit;
    }
    /* And what it is due at now: where the move took it. */
    move.toDate = self.dueDate;
    move.toMileageQuantity = self.dueMileageQuantity;
    move.toMileageDistanceUnit = self.dueMileageDistanceUnit;
    return move;
}

- (BOOL)lb_cancelOn:(NSDate *)day replacementDueDate:(NSDate *)dueDate mileage:(NSDecimalNumber *)mileage unit:(DistanceUnit *)unit
                 by:(User *)user at:(NSDate *)now replacement:(Reminder **)replacement error:(NSError **)error {
    if (replacement) *replacement = nil;
    if (!self.lb_isOpen) return LBFail(error, @"Only an open reminder is cancelled");
    if (mileage && !unit) unit = self.dueMileageDistanceUnit;
    if ((mileage == nil) != (unit == nil)) return LBFail(error, @"A distance is a quantity and its unit");
    Reminder *made = nil;
    if (dueDate || mileage) {
        if (!self.id) return LBFail(error, @"The reminder has no id yet");
        made = LBNewReminder(self.vehicle, LBNamedUUID([@"replacement of " stringByAppendingString:LBIDText(self.id)]),
                             self.managedObjectContext);
        if (!made) return LBFail(error, @"The reminder's replacement was made already");
        if (self.schedule) {
            /* Due where the owner says; counted from where the one it
               replaces was. */
            made.schedule = self.schedule;
            made.countedFromDate = self.countedFromDate;
            made.countedFromMileageQuantity = self.countedFromMileageQuantity;
            made.countedFromMileageDistanceUnit = self.countedFromMileageDistanceUnit;
        } else {
            made.task = self.task;
            made.expenseKind = self.expenseKind;
            made.checklist = self.checklist;
        }
        made.enteredBy = user;
        made.setAt = now;
        made.dueDate = dueDate ? LBDay(dueDate) : nil;
        made.dueMileageQuantity = mileage;
        made.dueMileageDistanceUnit = mileage ? unit : nil;
        made.replaced = self;
    }
    self.cancelDate = day ? LBDay(day) : LBOwnerDay(self.vehicle, now);
    if (replacement) *replacement = made;
    return YES;
}

@end

#pragma mark Settling: what a vehicle's events close

/* A reminder deleted, with what is of it (its moves, its attachments). */
static void LBDeleteReminder(Reminder *reminder) {
    NSManagedObjectContext *context = reminder.managedObjectContext;
    for (Rescheduling *moved in [reminder.reschedulings copy]) [context deleteObject:moved];
    for (Attachment *attached in [reminder.attachments copy]) [context deleteObject:attached];
    [context deleteObject:reminder];
}

/* A place in a schedule's run of reminders: a reminder there, or the next
   one that closing the one before makes, not made yet. */
@interface LBSlot : NSObject
@property (nonatomic, strong) Reminder *reminder;
@property (nonatomic, strong) NSUUID *uuid;
// Whose closing makes it (a next one); nil for a first reminder, a
// replacement, or one left as it is.
@property (nonatomic, strong) LBSlot *source;
// What closes it; nil: open.
@property (nonatomic, strong) Event *event;
// Left as it is: cancelled, or done with no event.
@property (nonatomic) BOOL fixed;
// Its source closed otherwise than it is: it is due anew.
@property (nonatomic) BOOL dueAnew;
@end

@implementation LBSlot
@end

/* A schedule's run: its reminders and events, as entering its vehicle's
   events afresh, in order, leaves them. */
@interface LBRun : NSObject
@property (nonatomic, strong) Schedule *schedule;
@property (nonatomic, strong) NSMutableArray<LBSlot *> *slots;
@property (nonatomic, strong) NSMutableDictionary<NSUUID *, Reminder *> *byID;
@property (nonatomic, strong) NSMutableSet<NSUUID *> *nextIDs;
@property (nonatomic, strong) NSArray<Reminder *> *roots;
@property (nonatomic) NSUInteger nextRoot;
@end

@implementation LBRun

- (LBSlot *)slotOf:(Reminder *)reminder uuid:(NSUUID *)uuid source:(LBSlot *)source {
    for (LBSlot *slot in _slots) {
        if (reminder && slot.reminder == reminder) return nil;   /* no reminder twice: a cycle */
    }
    LBSlot *slot = [[LBSlot alloc] init];
    slot.reminder = reminder;
    slot.uuid = reminder.id ?: uuid;
    slot.source = source;
    slot.fixed = reminder && (reminder.cancelDate || (reminder.doneAt && !reminder.event));
    [_slots addObject:slot];
    return slot;
}

- (LBSlot *)takeRoot {
    while (_nextRoot < _roots.count) {
        LBSlot *slot = [self slotOf:_roots[_nextRoot++] uuid:nil source:nil];
        if (slot) return slot;
    }
    return nil;
}

/* From the slot, the first that an event may close: past a cancelled one
   to its replacement, past one done with no event to its next, as they
   are; else the next first reminder. */
- (LBSlot *)openFrom:(LBSlot *)slot {
    while (slot && slot.fixed) {
        Reminder *reminder = slot.reminder;
        Reminder *after = reminder.cancelDate ? reminder.replacement : _byID[LBNextIDOf(reminder.id) ?: [NSUUID UUID]];
        slot = after && !after.isDeleted ? [self slotOf:after uuid:nil source:nil] : [self takeRoot];
    }
    return slot;
}

- (instancetype)initWithSchedule:(Schedule *)schedule events:(NSArray<Event *> *)events {
    if (!(self = [super init])) return nil;
    _schedule = schedule;
    _slots = [NSMutableArray array];
    _byID = [NSMutableDictionary dictionary];
    _nextIDs = [NSMutableSet set];
    NSMutableArray *reminders = [NSMutableArray array];
    for (Reminder *reminder in schedule.reminders) {
        if (reminder.isDeleted) continue;
        [reminders addObject:reminder];
        if (reminder.id) {
            _byID[reminder.id] = reminder;
            [_nextIDs addObject:LBNextIDOf(reminder.id)];
        }
    }
    [reminders sortUsingFunction:LBReminderOrder context:NULL];
    NSMutableArray *roots = [NSMutableArray array];
    for (Reminder *reminder in reminders) {
        BOOL replaces = reminder.replaced && !reminder.replaced.isDeleted;
        if (![_nextIDs containsObject:reminder.id ?: [NSUUID UUID]] && !replaces) [roots addObject:reminder];
    }
    _roots = roots;
    /* What did the reminders of the schedules it goes on from is theirs. */
    NSMutableSet<Event *> *theirs = [NSMutableSet set];
    for (Schedule *before = schedule.continued; before && !before.isDeleted; before = before.continued) {
        for (Reminder *reminder in before.reminders) {
            if (reminder.event && !reminder.isDeleted) [theirs addObject:reminder.event];
        }
        if (before == schedule) break;
    }
    LBSlot *slot = [self takeRoot];
    for (Event *event in events) {
        slot = [self openFrom:slot];
        if (!slot) break;
        if ([theirs containsObject:event]) continue;
        if (!LBDoesWork(event, schedule.task, schedule.expenseKind, schedule.checklist, schedule.planTask.stockItem)) continue;
        NSDate *setOn = slot.reminder ? (slot.reminder.setAt ? LBOwnerDay(schedule.vehicle, slot.reminder.setAt) : nil)
                                      : (slot.source.event ? LBEventDay(slot.source.event) : nil);
        if (!setOn || [setOn compare:LBEventDay(event)] == NSOrderedDescending) continue;
        slot.event = event;
        NSDate *dueDate;
        NSDecimalNumber *dueMileage;
        DistanceUnit *dueUnit;
        if (LBNextDue(schedule, event, &dueDate, &dueMileage, &dueUnit)) {
            /* A schedule gone on in another, or ended, makes no next of its own: past
               its reminders, the run is the other's. */
            NSUUID *next = LBNextIDOf(slot.uuid);
            BOOL continued = (schedule.continuation && !schedule.continuation.isDeleted) || schedule.endedOn;
            LBSlot *made = _byID[next] || !continued ? [self slotOf:_byID[next] uuid:next source:slot] : nil;
            slot = made ?: [self takeRoot];
        } else {
            slot = [self takeRoot];
        }
    }
    /* A next whose source closes otherwise than it is now is due anew. */
    for (LBSlot *each in _slots) {
        each.dueAnew = each.source && (!each.reminder || !each.source.reminder || !LBDoneAsBy(each.source.reminder, each.source.event));
    }
    return self;
}

/* The schedule's reminders that the run leaves out: the next ones of
   reminders it does not close. */
- (NSArray<Reminder *> *)left {
    NSMutableSet *run = [NSMutableSet set];
    for (LBSlot *slot in _slots) {
        if (slot.reminder) [run addObject:slot.reminder];
    }
    NSMutableArray *left = [NSMutableArray array];
    for (Reminder *reminder in [_byID.allValues sortedArrayUsingFunction:LBReminderOrder context:NULL]) {
        if (![run containsObject:reminder] && [_nextIDs containsObject:reminder.id]) [left addObject:reminder];
    }
    return left;
}

/* The reminders the user changed that the run would change. */
- (void)addTouchedTo:(NSMutableArray<Reminder *> *)touched {
    for (LBSlot *slot in _slots) {
        if (slot.reminder && slot.dueAnew && slot.reminder.lb_isTouched) [touched addObject:slot.reminder];
    }
    for (Reminder *reminder in [self left]) {
        if (reminder.lb_isTouched) [touched addObject:reminder];
    }
}

- (void)apply {
    Vehicle *vehicle = _schedule.vehicle;
    for (LBSlot *slot in _slots) {
        Reminder *reminder = slot.reminder;
        if (slot.dueAnew) {
            Event *source = slot.source.event;
            if (!reminder) {
                reminder = LBNewReminder(vehicle, slot.uuid, _schedule.managedObjectContext);
                if (!reminder) continue;
                reminder.schedule = _schedule;
                reminder.enteredBy = LBActorOf(source);
                slot.reminder = reminder;
            }
            NSDate *dueDate;
            NSDecimalNumber *dueMileage;
            DistanceUnit *dueUnit;
            LBNextDue(_schedule, source, &dueDate, &dueMileage, &dueUnit);
            reminder.setAt = source.timestamp;
            reminder.dueDate = dueDate;
            reminder.dueMileageQuantity = dueMileage;
            reminder.dueMileageDistanceUnit = dueUnit;
            LBCountFrom(reminder, LBEventDay(source), source.mileageQuantity, source.mileageDistanceUnit);
        }
        if (slot.fixed || !reminder || LBDoneAsBy(reminder, slot.event)) continue;
        if (slot.event) {
            LBDoneBy(reminder, slot.event);
        } else {
            reminder.event = nil;
            reminder.doneAt = nil;
            reminder.doneMileageQuantity = nil;
            reminder.doneMileageDistanceUnit = nil;
        }
    }
    for (Reminder *reminder in [self left]) LBDeleteReminder(reminder);
    /* Done by an event no longer of the run (a first reminder past where
       the run ended): open. */
    for (Reminder *reminder in _byID.allValues) {
        if (reminder.isDeleted || !reminder.event) continue;
        BOOL inRun = NO;
        for (LBSlot *slot in _slots) {
            if (slot.reminder == reminder) inRun = YES;
        }
        if (!inRun) {
            reminder.event = nil;
            reminder.doneAt = nil;
            reminder.doneMileageQuantity = nil;
            reminder.doneMileageDistanceUnit = nil;
        }
    }
}

@end

/* A one-off reminder: closed by the first of the events that may close it;
   one cancelled, or done with no event, as it is. */
static Event *LBFirstCloser(Reminder *reminder, NSArray<Event *> *events) {
    for (Event *event in events) {
        if (!reminder.setAt || [LBOwnerDay(reminder.vehicle, reminder.setAt) compare:LBEventDay(event)] == NSOrderedDescending) continue;
        if (LBDoesWork(event, reminder.task, reminder.expenseKind, reminder.checklist, nil)) return event;
    }
    return nil;
}

@implementation NSManagedObjectContext (LBSettling)

- (BOOL)lb_settleVehicles:(NSSet<Vehicle *> *)vehicles without:(Event *)without force:(BOOL)force error:(NSError **)error {
    NSMutableArray<LBRun *> *runs = [NSMutableArray array];
    NSMutableArray<NSArray *> *oneOffs = [NSMutableArray array];   /* reminder, its closer (or NSNull) */
    NSMutableArray<Reminder *> *touched = [NSMutableArray array];
    for (Vehicle *vehicle in [vehicles.allObjects sortedArrayUsingFunction:LBIDOrder context:NULL]) {
        if (vehicle.isDeleted) continue;
        NSMutableArray<Event *> *events = [NSMutableArray array];
        for (Event *event in LBEventsOf(vehicle)) {
            if (event != without) [events addObject:event];
        }
        [events sortUsingFunction:LBEventOrder context:NULL];
        NSArray *records = [vehicle.records.allObjects sortedArrayUsingFunction:LBIDOrder context:NULL];
        for (Record *record in records) {
            if (record.isDeleted || record.vehicle != vehicle) continue;
            if ([record isKindOfClass:[Schedule class]]) {
                LBRun *run = [[LBRun alloc] initWithSchedule:(Schedule *)record events:events];
                [run addTouchedTo:touched];
                [runs addObject:run];
            } else if ([record isKindOfClass:[Reminder class]] && !((Reminder *)record).schedule) {
                Reminder *reminder = (Reminder *)record;
                if (reminder.cancelDate || (reminder.doneAt && !reminder.event)) continue;
                [oneOffs addObject:@[ reminder, LBFirstCloser(reminder, events) ?: [NSNull null] ]];
            }
        }
    }
    if (touched.count && !force) {
        if (error) {
            NSString *what = touched.count == 1 ? @"A reminder made next has been changed since, and would have to change"
                                                : @"Reminders made next have been changed since, and would have to change";
            *error = [NSError errorWithDomain:LBProceduresErrorDomain code:LBProceduresErrorNextReminderTouched
                                     userInfo:@{ NSLocalizedDescriptionKey: [what stringByAppendingString:@": delete them too?"],
                                                 LBNextRemindersErrorKey: touched }];
        }
        return NO;
    }
    for (LBRun *run in runs) [run apply];
    for (NSArray *oneOff in oneOffs) {
        Reminder *reminder = oneOff[0];
        Event *closer = oneOff[1] == [NSNull null] ? nil : oneOff[1];
        if (LBDoneAsBy(reminder, closer)) continue;
        if (closer) {
            LBDoneBy(reminder, closer);
        } else {
            reminder.event = nil;
            reminder.doneAt = nil;
            reminder.doneMileageQuantity = nil;
            reminder.doneMileageDistanceUnit = nil;
        }
    }
    return YES;
}

@end

@implementation StockUnit (LBProcedures)

/* The changes that fitted it, in time's order. */
static NSArray<ComponentChange *> *LBFittings(StockUnit *unit) {
    NSMutableArray *fittings = [NSMutableArray array];
    for (ComponentChange *change in unit.componentChanges) {
        if (!change.isDeleted && change.timestamp) [fittings addObject:change];
    }
    return [fittings sortedArrayUsingComparator:^NSComparisonResult(ComponentChange *a, ComponentChange *b) { return [a.timestamp compare:b.timestamp]; }];
}

/* What ends a fitting: the first change after it that removed the unit (or
   the unit it was fitted into), or fitted it elsewhere; nil, it is on still. */
static ComponentChange *LBFittingEnd(StockUnit *unit, ComponentChange *fitting) {
    ComponentChange *end = nil;
    NSMutableSet *ends = [NSMutableSet setWithSet:unit.wasRemovedByComponentChanges];
    [ends unionSet:unit.componentChanges];
    if (fitting.host) [ends unionSet:fitting.host.wasRemovedByComponentChanges];
    for (ComponentChange *change in ends) {
        if (change == fitting || change.isDeleted || !change.timestamp || [change.timestamp compare:fitting.timestamp] != NSOrderedDescending) continue;
        if (!end || [change.timestamp compare:end.timestamp] == NSOrderedAscending) end = change;
    }
    return end;
}

static NSDecimalNumber *LBKm(Event *event) {
    if (!event.mileageQuantity || !event.mileageDistanceUnit.factor) return nil;
    return [event.mileageQuantity decimalNumberByMultiplyingBy:event.mileageDistanceUnit.factor];
}

/* How far the vehicle had come by the moment, in kilometres: the furthest
   of its events' readings then, a trip's where it ended once it had (a
   trip's own reading is where it began). nil: none at a distance. */
static NSDecimalNumber *LBReachedBy(Vehicle *vehicle, NSDate *moment) {
    NSDecimalNumber *furthest = nil;
    for (Event *event in LBEventsOf(vehicle)) {
        if ([event.timestamp compare:moment] == NSOrderedDescending) continue;
        NSDecimalNumber *km = LBKm(event);
        if ([event isKindOfClass:[Trip class]]) {
            Trip *trip = (Trip *)event;
            if (trip.distanceQuantity && trip.distanceDistanceUnit.factor && (!trip.moment || [trip.moment compare:moment] != NSOrderedDescending))
                km = [trip.distanceQuantity decimalNumberByMultiplyingBy:trip.distanceDistanceUnit.factor];
        }
        if (km && (!furthest || [km compare:furthest] == NSOrderedDescending)) furthest = km;
    }
    return furthest;
}

- (NSDecimalNumber *)lb_wornIn:(DistanceUnit *)unit {
    if (!unit.factor) return nil;
    NSDecimalNumber *km = nil;
    for (ComponentChange *fitting in LBFittings(self)) {
        NSDecimalNumber *from = LBKm(fitting);
        if (!from) continue;
        ComponentChange *end = LBFittingEnd(self, fitting);
        /* To the change that ended it on this vehicle, at its reading; else
           (fitted elsewhere next, or on still) as far as this vehicle had
           come by then. */
        NSDate *untilMoment = end ? end.timestamp : [NSDate date];
        NSDecimalNumber *to = end && [end.vehicle isEqual:fitting.vehicle] && LBKm(end) ? LBKm(end) : LBReachedBy(fitting.vehicle, untilMoment);
        if (!to) continue;
        NSDecimalNumber *covered = [to decimalNumberBySubtracting:from];
        if (fitting.skipsVirtualTrips) {
            for (Event *event in LBEventsOf(fitting.vehicle)) {
                if (![event isKindOfClass:[Trip class]] || !((Trip *)event).isVirtual) continue;
                if ([event.timestamp compare:fitting.timestamp] == NSOrderedAscending) continue;
                if ([event.timestamp compare:untilMoment] != NSOrderedAscending) continue;
                Trip *trip = (Trip *)event;
                NSDecimalNumber *start = LBKm(trip), *finish = trip.distanceQuantity && trip.distanceDistanceUnit.factor
                    ? [trip.distanceQuantity decimalNumberByMultiplyingBy:trip.distanceDistanceUnit.factor] : nil;
                if (start && finish) covered = [covered decimalNumberBySubtracting:[finish decimalNumberBySubtracting:start]];
            }
        }
        if ([covered compare:[NSDecimalNumber zero]] == NSOrderedAscending) covered = [NSDecimalNumber zero];
        km = km ? [km decimalNumberByAdding:covered] : covered;
    }
    if (!km) return nil;
    NSDecimalNumberHandler *whole = [NSDecimalNumberHandler decimalNumberHandlerWithRoundingMode:NSRoundPlain scale:0 raiseOnExactness:NO
                                                                                   raiseOnOverflow:NO raiseOnUnderflow:NO raiseOnDivideByZero:NO];
    return [km decimalNumberByDividingBy:unit.factor withBehavior:whole];
}

- (Vehicle *)lb_fittedTo {
    ComponentChange *last = LBFittings(self).lastObject;
    if (!last || LBFittingEnd(self, last)) return nil;
    return last.vehicle;
}

- (Asset *)lb_fittedToAt:(NSDate *)moment {
    ComponentChange *on = nil;
    for (ComponentChange *fitting in LBFittings(self)) {
        if ([fitting.timestamp compare:moment] == NSOrderedDescending) break;
        on = fitting;
    }
    if (!on) return nil;
    ComponentChange *end = LBFittingEnd(self, on);
    return end && [end.timestamp compare:moment] != NSOrderedDescending ? nil : on.vehicle;
}

@end

#pragma mark Components and readings, settled as a save is

/* A vehicle with no meter: its events' readings worked out from its trips,
   in time's order (at a moment, what was there before a trip begun then),
   from what it was acquired at: a trip begins where the last ended, and
   ends what it covered on. */
static void LBSettleTripReadings(NSManagedObjectContext *context) {
    NSMutableSet<Vehicle *> *vehicles = [NSMutableSet set];
    NSMutableSet *objects = [NSMutableSet setWithSet:context.insertedObjects];
    [objects unionSet:context.updatedObjects];
    for (NSManagedObject *object in objects) {
        if ([object isKindOfClass:[Event class]] && ((Event *)object).vehicle) [vehicles addObject:((Event *)object).vehicle];
        if ([object isKindOfClass:[Asset class]]) [vehicles addObject:(Vehicle *)object];
    }
    for (Vehicle *vehicle in vehicles) {
        if (!vehicle.hasNoMeter || vehicle.isDeleted) continue;
        NSArray<Event *> *events = [LBEventsOf(vehicle) sortedArrayUsingComparator:^NSComparisonResult(Event *a, Event *b) {
            NSComparisonResult order = [a.timestamp compare:b.timestamp];
            if (order != NSOrderedSame) return order;
            /* At one moment, what is not a trip first: it is at the trip's start. */
            return ([a isKindOfClass:[Trip class]] ? 1 : 0) - ([b isKindOfClass:[Trip class]] ? 1 : 0);
        }];
        DistanceUnit *unit = vehicle.purchaseMileageDistanceUnit;
        for (Event *event in events) unit = unit ?: event.mileageDistanceUnit;
        if (!unit.factor) {
            NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:NSStringFromClass([DistanceUnit class])];
            fetch.predicate = [NSPredicate predicateWithFormat:@"code == %@", @"km"];
            unit = [[context executeFetchRequest:fetch error:NULL] firstObject];
        }
        if (!unit.factor) continue;
        NSDecimalNumber *reading = vehicle.purchaseMileageQuantity && vehicle.purchaseMileageDistanceUnit.factor
            ? [[vehicle.purchaseMileageQuantity decimalNumberByMultiplyingBy:vehicle.purchaseMileageDistanceUnit.factor] decimalNumberByDividingBy:unit.factor]
            : [NSDecimalNumber zero];
        for (Event *event in events) {
            if (![event.mileageQuantity isEqual:reading] || event.mileageDistanceUnit != unit) {
                event.mileageQuantity = reading;
                event.mileageDistanceUnit = unit;
            }
            if (![event isKindOfClass:[Trip class]]) continue;
            Trip *trip = (Trip *)event;
            NSDecimalNumber *length = trip.lengthQuantity && trip.lengthDistanceUnit.factor
                ? [[trip.lengthQuantity decimalNumberByMultiplyingBy:trip.lengthDistanceUnit.factor] decimalNumberByDividingBy:unit.factor]
                : [NSDecimalNumber zero];
            NSDecimalNumber *end = [reading decimalNumberByAdding:length];
            if (![trip.distanceQuantity isEqual:end] || trip.distanceDistanceUnit != unit) {
                trip.distanceQuantity = end;
                trip.distanceDistanceUnit = unit;
            }
            reading = end;
        }
    }
}

/* A component change new: the unit it fits, where it is in stock, moved
   out (Fitted); the one it removes, put away, moved back in there
   (Removed). Their moves of its, by name. */
static void LBMoveFittedUnits(NSManagedObjectContext *context) {
    for (NSManagedObject *object in context.insertedObjects) {
        if (![object isKindOfClass:[ComponentChange class]]) continue;
        ComponentChange *change = (ComponentChange *)object;
        User *user = change.enteredBy ?: change.driver;
        NSDate *moment = change.timestamp ?: [NSDate date];
        StockUnit *fitted = change.stockUnit;
        if (fitted.location && fitted.stockItem && !change.moves.count) {
            Move *out = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Move class]) inManagedObjectContext:context];
            out.id = LBNamedUUID([@"fitted by " stringByAppendingString:LBIDText(change.id)]);
            out.stockItem = fitted.stockItem;
            out.stockUnit = fitted;
            out.moved = [NSDecimalNumber one];
            out.source = fitted.location;
            out.adjustmentReason = @"Fitted";
            out.moment = moment;
            out.user = user;
            out.componentChange = change;
        }
        StockUnit *removed = change.removedStockUnit;
        if (removed && change.location && removed.stockItem) {
            Move *back = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Move class]) inManagedObjectContext:context];
            back.id = LBNamedUUID([@"removed by " stringByAppendingString:LBIDText(change.id)]);
            back.stockItem = removed.stockItem;
            back.stockUnit = removed;
            back.moved = [NSDecimalNumber one];
            back.destination = change.location;
            back.adjustmentReason = @"Removed";
            back.moment = [moment dateByAddingTimeInterval:1];
            back.user = user;
            back.componentChange = change;
        }
    }
}

@implementation Record (LBProcedures)

+ (Record *)lb_newOfKind:(NSString *)entityName of:(Vehicle *)vehicle by:(User *)user inContext:(NSManagedObjectContext *)context {
    Record *record = [NSEntityDescription insertNewObjectForEntityForName:entityName inManagedObjectContext:context];
    [record lb_fillInNewOf:vehicle by:user];
    return record;
}

- (void)lb_fillInNewOf:(Vehicle *)vehicle by:(User *)user {
    NSString *currency = user.lbCurrency ?: LBDeviceCurrency();
    self.enteredBy = user;
    if ([self isKindOfClass:[Event class]]) {
        Event *event = (Event *)self;
        event.timestamp = LBNow();
        event.timeZone = [NSTimeZone localTimeZone].name;
        event.driver = user;
    }
    for (Class metered in @[ [FillUp class], [Service class], [Trip class], [TyreChange class], [MeterReading class], [Inspection class] ]) {
        if ([self isKindOfClass:metered]) ((Event *)self).mileageDistanceUnit = user.lb_distanceUnit;
    }
    if ([self isKindOfClass:[FillUp class]]) {
        FillUp *fillUp = (FillUp *)self;
        fillUp.fuel = vehicle.fuel;
        fillUp.filledTheTank = YES;
        fillUp.volumeVolumeUnit = user.lb_volumeUnit;
        fillUp.totalCurrency = currency;
    }
    if ([self isKindOfClass:[Expense class]]) self.totalCurrency = currency;
    if ([self isKindOfClass:[Service class]]) {
        Service *service = (Service *)self;
        service.currency = currency;
        service.workState = LBWorkDone;
        service.maintenanceType = [MaintenanceType lb_named:LBPreventivePredetermined inContext:self.managedObjectContext];
    }
    if ([self isKindOfClass:[Income class]]) ((Income *)self).earnedCurrency = currency;
    if ([self isKindOfClass:[Trip class]]) {
        Trip *trip = (Trip *)self;
        trip.moment = LBNow();
        trip.distanceDistanceUnit = user.lb_distanceUnit;
    }
    self.vehicle = vehicle;
}

- (Attachment *)lb_attach:(NSData *)content named:(NSString *)fileName {
    Attachment *attachment = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Attachment class])
                                                           inManagedObjectContext:self.managedObjectContext];
    attachment.id = [NSUUID UUID];
    attachment.fileName = fileName.length ? fileName : [attachment.id.UUIDString.lowercaseString stringByAppendingPathExtension:@"jpg"];
    attachment.content = content;
    attachment.record = self;
    return attachment;
}

- (BOOL)lb_discardKeepingNextReminders:(NSNumber *)keep error:(NSError **)error {
    if (keep.boolValue) {
        return LBFail(error, @"A reminder is done only by an event: the next one is kept only if the record is; delete it too, or keep "
                             @"the record");
    }
    if ([self isKindOfClass:[Event class]] && self.vehicle) {
        if (![self.managedObjectContext lb_settleVehicles:[NSSet setWithObject:self.vehicle] without:(Event *)self force:keep != nil
                                                    error:error]) {
            return NO;
        }
    }
    [self.managedObjectContext deleteObject:self];
    return YES;
}

/* Its moment: an event's, a document's or a tyre set's date. */
static NSDate *LBMomentOf(Record *record) {
    if ([record isKindOfClass:[Event class]]) return ((Event *)record).timestamp;
    if ([record isKindOfClass:[Document class]]) return ((Document *)record).date;
    if ([record isKindOfClass:[TyreSet class]]) return ((TyreSet *)record).date;
    return nil;
}

- (NSArray<Asset *> *)lb_concerns {
    NSMutableArray<Asset *> *concerns = [NSMutableArray array];
    NSDate *moment = LBMomentOf(self) ?: [NSDate date];
    /* Up a step at a time; the model keeps the hierarchy acyclic, and a
       cycle (being changed) ends where it comes back. */
    for (Asset *asset = self.vehicle; asset && !asset.isDeleted && ![concerns containsObject:asset];
         asset = [asset.stockUnit lb_fittedToAt:moment]) {
        [concerns addObject:asset];
    }
    return concerns;
}

@end

@implementation Inspection (LBProcedures)

- (Answer *)lb_answerOf:(Question *)question {
    for (Answer *answer in self.answers) {
        if (answer.question == question && !answer.isDeleted) return answer;
    }
    return nil;
}

- (Answer *)lb_answerTo:(Question *)question {
    Answer *answer = [self lb_answerOf:question];
    if (answer) return answer;
    answer = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Answer class]) inManagedObjectContext:self.managedObjectContext];
    answer.id = [NSUUID UUID];
    answer.question = question;
    answer.inspection = self;
    return answer;
}

@end

@implementation Asset (LBProcedures)

- (VehicleDriver *)lb_shareWithEmail:(NSString *)typed error:(NSError **)error {
    NSString *email = [typed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].lowercaseString;
    if (![email containsString:@"@"]) return LBFail(error, @"An email, of whoever is to drive it."), nil;
    User *user = [User lb_withEmail:email inContext:self.managedObjectContext];
    if (user == self.owner) return LBFail(error, @"It is theirs: they own it."), nil;
    for (VehicleDriver *shared in self.vehicleDrivers) {
        if (!shared.isDeleted && shared.user == user) return shared;
    }
    VehicleDriver *sharing = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([VehicleDriver class])
                                                           inManagedObjectContext:self.managedObjectContext];
    sharing.vehicle = (Vehicle *)self;
    sharing.user = user;
    return sharing;
}

- (NSArray<Record *> *)lb_concerningRecords {
    /* It, and every asset ever fitted in it (a step at a time down its
       component changes); of theirs, the records that concern it. */
    NSMutableOrderedSet<Asset *> *assets = [NSMutableOrderedSet orderedSetWithObject:self];
    for (NSUInteger i = 0; i < assets.count; i++) {
        for (Record *record in assets[i].records) {
            if (record.isDeleted || ![record isKindOfClass:[ComponentChange class]]) continue;
            Asset *fitted = ((ComponentChange *)record).stockUnit.asset;
            if (fitted && !fitted.isDeleted) [assets addObject:fitted];
        }
    }
    NSMutableArray<Record *> *records = [NSMutableArray array];
    for (Asset *asset in assets) {
        for (Record *record in asset.records) {
            if (record.isDeleted) continue;
            if (asset == self || [record.lb_concerns containsObject:self]) [records addObject:record];
        }
    }
    return records;
}

@end

static NSArray *LBInIDOrder(id<NSFastEnumeration> objects);

/* Repairs only of failures that concern the service's asset (docs/CSDP.md,
   Service repaired Failure): the services changed, and those of the
   failures changed. */
static BOOL LBCheckRepairs(NSManagedObjectContext *context, NSError **error) {
    NSMutableSet<Service *> *services = [NSMutableSet set];
    NSMutableSet *objects = [NSMutableSet setWithSet:context.insertedObjects];
    [objects unionSet:context.updatedObjects];
    for (NSManagedObject *object in objects) {
        if ([object isKindOfClass:[Service class]]) [services addObject:(Service *)object];
        if ([object isKindOfClass:[Failure class]]) [services unionSet:((Failure *)object).services];
    }
    for (Service *service in LBInIDOrder(services)) {
        if (service.isDeleted || !service.vehicle) continue;
        for (Failure *failure in LBInIDOrder(service.failures)) {
            if (failure.isDeleted || [failure.lb_concerns containsObject:service.vehicle]) continue;
            return LBFail(error, [NSString stringWithFormat:@"A service of %@ repairs only its failures and those of what was fitted in it "
                                                            @"then: not a failure of %@",
                                                            service.vehicle.vehicleName ?: @"an asset",
                                                            failure.vehicle.vehicleName ?: @"another asset"]);
        }
    }
    return YES;
}

#pragma mark Automatic completion

/* Whether an event saved changes what it does: new, or changed in its
   moment, vehicle, distance, kind, checklist, items or the component it
   fitted. */
static BOOL LBChangesWork(Event *event) {
    if (event.isInserted) return YES;
    NSSet<NSString *> *keys = [NSSet setWithObjects:NSStringFromSelector(@selector(timestamp)), NSStringFromSelector(@selector(vehicle)),
                                                    NSStringFromSelector(@selector(mileageQuantity)),
                                                    NSStringFromSelector(@selector(mileageDistanceUnit)), NSStringFromSelector(@selector(expenseKind)),
                                                    NSStringFromSelector(@selector(checklist)), NSStringFromSelector(@selector(serviceItems)),
                                                    NSStringFromSelector(@selector(stockUnit)), nil];
    return [keys intersectsSet:[NSSet setWithArray:event.changedValues.allKeys]];
}

/* A labour's cost and an item's cost are in their service's currency:
   said where an amount was given and its currency not, and changed with
   the service's where they were in the one it had. */
static void LBPriceInTheServicesCurrency(NSManagedObjectContext *context) {
    NSMutableSet *objects = [NSMutableSet setWithSet:context.insertedObjects];
    [objects unionSet:context.updatedObjects];
    for (NSManagedObject *object in objects) {
        if (object.isDeleted) continue;
        if ([object isKindOfClass:[Service class]] && object.changedValues[@"currency"] && !object.isInserted) {
            Service *service = (Service *)object;
            NSString *was = [service committedValuesForKeys:@[ @"currency" ]][@"currency"];
            if (![was isKindOfClass:[NSString class]] || !service.currency) continue;
            for (ServiceItem *item in service.serviceItems) {
                if ([item.costCurrency isEqualToString:was]) item.costCurrency = service.currency;
            }
            for (Labour *labour in service.labours) {
                if ([labour.labourCostCurrency isEqualToString:was]) labour.labourCostCurrency = service.currency;
            }
        } else if ([object isKindOfClass:[Labour class]]) {
            Labour *labour = (Labour *)object;
            if (labour.labourCostAmount && !labour.labourCostCurrency) labour.labourCostCurrency = labour.service.currency;
        } else if ([object isKindOfClass:[ServiceItem class]]) {
            ServiceItem *item = (ServiceItem *)object;
            if (item.costAmount && !item.costCurrency) item.costCurrency = item.service.currency;
        }
    }
}

#pragma mark Condition-based work

static NSArray *LBInIDOrder(id<NSFastEnumeration> objects);

/* The task an answer calls for (docs/CSDP.md, Checklists and inspections):
   the first of its options, in order, that calls for one; for a
   measurement out of its question's limits, the question's; nil, none. */
static NSString *LBTaskCalledFor(Answer *answer) {
    Question *question = answer.question;
    if ([question.answerKind isEqualToString:@"Measurement"]) {
        NSDecimalNumber *reading = answer.reading;
        if (!reading || !question.task) return nil;
        BOOL below = question.lowerLimit && [reading compare:question.lowerLimit] == NSOrderedAscending;
        BOOL above = question.upperLimit && [reading compare:question.upperLimit] == NSOrderedDescending;
        return below || above ? question.task : nil;
    }
    NSArray *chosen = [answer.options.allObjects sortedArrayUsingDescriptors:@[ [NSSortDescriptor sortDescriptorWithKey:@"position" ascending:YES] ]];
    for (Option *option in chosen) {
        if (!option.isDeleted && option.task.length) return option.task;
    }
    return nil;
}

/* Each answer saved that calls for a task raises a work request for it,
   once: made when the inspection was, by who went through it, its title
   the task; the owner orders it or turns it down. An answer that no longer
   calls for one takes back its request, while nothing was done with it
   (neither ordered nor turned down). */
static void LBRaiseRequestsOfAnswers(NSManagedObjectContext *context) {
    NSMutableSet *objects = [NSMutableSet setWithSet:context.insertedObjects];
    [objects unionSet:context.updatedObjects];
    for (NSManagedObject *object in LBInIDOrder(objects)) {
        if (![object isKindOfClass:[Answer class]] || object.isDeleted) continue;
        Answer *answer = (Answer *)object;
        Inspection *inspection = answer.inspection;
        NSString *task = LBTaskCalledFor(answer);
        WorkRequest *request = answer.workRequest;
        if (!task) {
            if (request && !request.isDeleted && !request.service && !request.turnedDownOn) [context deleteObject:request];
            continue;
        }
        if (request && !request.isDeleted) {
            if (!request.service && !request.turnedDownOn) request.title = task;
            continue;
        }
        if (!inspection || !answer.id) continue;
        request = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([WorkRequest class]) inManagedObjectContext:context];
        request.id = LBNamedUUID([@"request of " stringByAppendingString:LBIDText(answer.id)]);
        request.vehicle = inspection.vehicle;
        request.enteredBy = inspection.enteredBy ?: inspection.driver;
        request.requestedAt = inspection.timestamp ?: [NSDate date];
        request.requestedBy = inspection.driver ?: inspection.enteredBy;
        request.title = task;
        request.answer = answer;
    }
}

#pragma mark The maker's plans

/* Objects in the order of their ids, the same on every device. */
static NSArray *LBInIDOrder(id<NSFastEnumeration> objects) {
    NSMutableArray *list = [NSMutableArray array];
    for (id object in objects) [list addObject:object];
    NSString * (^key)(NSManagedObject *) = ^NSString *(NSManagedObject *object) {
        if (object.entity.attributesByName[@"id"]) return [[object valueForKey:@"id"] UUIDString] ?: @"";
        return object.objectID.URIRepresentation.absoluteString;
    };
    return [list sortedArrayUsingComparator:^NSComparisonResult(NSManagedObject *a, NSManagedObject *b) { return [key(a) compare:key(b)]; }];
}

/* The schedule of the asset that follows the plan task now (not ended);
   nil when none. */
static Schedule *LBPlanScheduleOf(Asset *asset, PlanTask *task) {
    for (Schedule *schedule in task.schedules) {
        if (!schedule.isDeleted && schedule.vehicle == asset && !schedule.endedOn) return schedule;
    }
    return nil;
}

/* Whether a usage interval can be counted on the asset's meter: of its
   dimension, or by trips' lengths (no meter) for a distance. */
static BOOL LBCountsOn(Asset *asset, DistanceUnit *unit) {
    if (!unit) return YES;
    if (!asset.meterUnit) return [unit.dimension isEqualToString:@"distance"];
    return [unit.dimension isEqualToString:asset.meterUnit.dimension];
}

/* The asset follows the plan task (docs/CSDP.md, derivation 17): its
   schedule of it, made where it has none, its work and intervals the plan
   task's (as PlanTaskOfSchedule and the others derive them at the save),
   started from where it is counted from (nil: as -lb_startFrom: has it)
   unless a reminder of it is open. A usage the asset's meter does not
   count is left out where the plan recurs by time too; refused where it
   recurs by that usage alone. */
static BOOL LBFollow(Asset *asset, PlanTask *task, NSDate *from, NSDecimalNumber *mileage, DistanceUnit *unit, NSError **error) {
    if (!asset || asset.isDeleted || !task || task.isDeleted) return YES;
    NSManagedObjectContext *context = asset.managedObjectContext;
    BOOL byUsage = task.intervalQuantity && task.intervalDistanceUnit && LBCountsOn(asset, task.intervalDistanceUnit);
    if (!byUsage && task.duration <= 0) {
        return LBFail(error, [NSString stringWithFormat:@"%@ cannot follow the plan of %@: it is counted in %@, and the asset's meter counts in %@",
                                                        asset.vehicleName ?: @"The asset", task.stockItem.itemName ?: @"its product",
                                                        task.intervalDistanceUnit.code ?: @"?", asset.meterUnit.code ?: @"its trips"]);
    }
    Schedule *schedule = LBPlanScheduleOf(asset, task);
    if (!schedule) {
        schedule = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Schedule class]) inManagedObjectContext:context];
        /* Its id named: the same on every device; after one ended, the
           next. */
        NSUInteger before = 0;
        for (Schedule *each in task.schedules) {
            if (each.vehicle == asset && !each.isDeleted) before++;
        }
        NSString *name = [NSString stringWithFormat:@"plan %@ of %@", LBIDText(task.id), LBIDText(asset.id)];
        if (before) name = [name stringByAppendingFormat:@" after %lu", (unsigned long)before];
        schedule.id = LBNamedUUID(name);
        schedule.vehicle = asset;
        schedule.enteredBy = asset.owner;
        schedule.planTask = task;
    }
    schedule.task = task.task;
    schedule.checklist = task.checklist;
    schedule.intervalQuantity = byUsage ? task.intervalQuantity : nil;
    schedule.intervalDistanceUnit = byUsage ? task.intervalDistanceUnit : nil;
    /* No time interval is none, not 0 (its least is 1). */
    if (task.duration > 0) schedule.duration = task.duration;
    else [schedule setValue:nil forKey:NSStringFromSelector(@selector(duration))];
    if (schedule.lb_openReminder) return YES;
    /* Set when it starts counting (the change, the day its unit came in),
       so that what is entered of the time since may do it. */
    NSDate *now = [NSDate date];
    NSDate *setAt = from && [from compare:now] == NSOrderedAscending ? from : now;
    return [schedule lb_startFrom:from mileage:mileage unit:unit by:asset.owner at:setAt error:error] != nil;
}

/* The schedule no longer followed (its unit taken off the asset, its plan
   task gone): ended today, its open reminder cancelled; it makes no more
   (docs/CSDP.md, derivation 17). */
static BOOL LBEndPlanSchedule(Schedule *schedule, NSError **error) {
    if (schedule.endedOn) return YES;
    NSDate *now = [NSDate date];
    schedule.endedOn = LBOwnerDay(schedule.vehicle, now);
    Reminder *open = schedule.lb_openReminder;
    if (!open) return YES;
    return [open lb_cancelOn:nil replacementDueDate:nil mileage:nil unit:nil by:schedule.vehicle.owner at:now replacement:NULL error:error];
}

/* When a unit came in: its first move's moment. */
static NSDate *LBCameIn(StockUnit *unit) {
    NSDate *first = nil;
    for (Move *move in unit.moves) {
        if (!move.isDeleted && move.moment && (!first || [move.moment compare:first] == NSOrderedAscending)) first = move.moment;
    }
    return first;
}

/* The plans the changes reach (docs/CSDP.md, derivation 17): a new asset
   follows its product's plan, counted from when its unit came in and what
   it was acquired at; a plan task new (no schedule follows it yet, as the
   migration's do) gives each asset of its product its schedule, counted
   from then, and each asset a unit of it is fitted to, counted from the
   change; a unit fitted (no asset itself) brings its item's plan to the asset, counted from
   the change, and one removed (not for another of its item: the change
   does the work then) takes it away; a plan task deleted ends its
   schedules. */
static BOOL LBFollowChangedPlans(NSManagedObjectContext *context, NSError **error) {
    for (NSManagedObject *object in LBInIDOrder(context.insertedObjects)) {
        if ([object isKindOfClass:[Asset class]]) {
            Asset *asset = (Asset *)object;
            for (PlanTask *task in LBInIDOrder(asset.stockUnit.stockItem.planTasks)) {
                if (!LBFollow(asset, task, LBCameIn(asset.stockUnit), asset.purchaseMileageQuantity, asset.purchaseMileageDistanceUnit, error)) {
                    return NO;
                }
            }
        } else if ([object isKindOfClass:[PlanTask class]]) {
            PlanTask *task = (PlanTask *)object;
            if (task.schedules.count) continue;
            for (StockUnit *unit in LBInIDOrder(task.stockItem.stockUnits)) {
                if (unit.isDeleted) continue;
                if (unit.asset && !LBFollow(unit.asset, task, nil, nil, nil, error)) return NO;
                ComponentChange *on = unit.asset ? nil : LBFittings(unit).lastObject;
                if (on && !LBFittingEnd(unit, on) && !LBFollow(on.vehicle, task, on.timestamp, on.mileageQuantity, on.mileageDistanceUnit, error)) {
                    return NO;
                }
            }
        } else if ([object isKindOfClass:[ComponentChange class]]) {
            ComponentChange *change = (ComponentChange *)object;
            /* A unit that is an asset follows its own plan: it brings none
               to what it is fitted in. */
            StockItem *fitted = change.stockUnit.asset ? nil : change.stockUnit.stockItem;
            StockItem *removed = change.removedStockUnit.asset ? nil : change.removedStockUnit.stockItem;
            if (removed && removed != fitted) {
                for (PlanTask *task in LBInIDOrder(removed.planTasks)) {
                    Schedule *schedule = LBPlanScheduleOf(change.vehicle, task);
                    if (schedule && !LBEndPlanSchedule(schedule, error)) return NO;
                }
            }
            for (PlanTask *task in LBInIDOrder(fitted.planTasks)) {
                if (!LBFollow(change.vehicle, task, change.timestamp, change.mileageQuantity, change.mileageDistanceUnit, error)) return NO;
            }
        }
    }
    for (NSManagedObject *object in LBInIDOrder(context.deletedObjects)) {
        if (![object isKindOfClass:[PlanTask class]]) continue;
        for (Schedule *schedule in LBInIDOrder(((PlanTask *)object).schedules)) {
            if (!schedule.isDeleted && !LBEndPlanSchedule(schedule, error)) return NO;
        }
    }
    return YES;
}

/* The note the migration gives a plan task whose work the product has
   at other intervals too (LBStockProcedures.m, LBPlansOfMigrated). */
static NSString * const LBConflictNote = @"From the logbook before plans:";

@implementation Schedule (LBPlans)

- (void)lb_takeOffPlan {
    PlanTask *plan = self.planTask;
    if (!plan) return;
    self.planTask = nil;
    StockItem *item = plan.stockItem;
    BOOL followed = NO;
    for (Schedule *other in plan.schedules) {
        if (!other.isDeleted) followed = YES;
    }
    if (!followed) [self.managedObjectContext deleteObject:plan];
    /* The same work of the product, now at one interval only: no conflict. */
    NSMutableArray<PlanTask *> *same = [NSMutableArray array];
    for (PlanTask *each in item.planTasks) {
        if (each.isDeleted || (each == plan && !followed)) continue;
        if ((each.task == plan.task || [each.task isEqualToString:plan.task]) && each.checklist == plan.checklist) [same addObject:each];
    }
    if (same.count == 1 && [same.firstObject.note hasPrefix:LBConflictNote]) same.firstObject.note = nil;
}

@end

@implementation NSManagedObjectContext (LBProcedures)

/* An asset deleted takes its records with it, as the model's Cascade did
   while every record was an asset's: those still holding it, and those its
   deletion has already let go of (their asset, as saved, deleted). */
- (void)lb_deleteRecordsOfDeletedAssets {
    NSMutableSet<Record *> *gone = [NSMutableSet set];
    for (NSManagedObject *object in self.deletedObjects) {
        if ([object isKindOfClass:[Asset class]]) [gone unionSet:((Asset *)object).records ?: [NSSet set]];
    }
    for (NSManagedObject *object in self.updatedObjects) {
        if (![object isKindOfClass:[Record class]] || ((Record *)object).vehicle) continue;
        id was = [object committedValuesForKeys:@[ @"vehicle" ]][@"vehicle"];
        if ([was isKindOfClass:[NSManagedObject class]] && [was isDeleted]) [gone addObject:(Record *)object];
    }
    for (Record *record in gone) {
        if (!record.isDeleted) [self deleteObject:record];
    }
}

- (BOOL)lb_prepareForSave:(NSError **)error {
    [self lb_deleteRecordsOfDeletedAssets];
    LBPriceInTheServicesCurrency(self);
    if (![self orm_prepareForSave:error]) return NO;
    ORMValidator *validator = [ORMValidator validatorNamed:@"Logbook" error:error];
    if (!validator) return NO;
    NSMutableSet<NSManagedObject *> *changed = [self.insertedObjects mutableCopy];
    [changed unionSet:self.updatedObjects];
    NSMutableArray<NSError *> *violations = [NSMutableArray array];
    for (NSManagedObject *object in changed) {
        if (!object.isDeleted) [violations addObjectsFromArray:[validator violationsOf:object deontic:NO]];
    }
    return [ORMValidator report:violations error:error];
}

- (BOOL)lb_completeRemindersOfChangedEvents:(NSError **)error {
    /* What closing a reminder reads first: the readings of a vehicle with
       no meter; and what a component change moves in stock. Then the
       plans the changes reach. */
    LBSettleTripReadings(self);
    LBMoveFittedUnits(self);
    LBRaiseRequestsOfAnswers(self);
    if (!LBCheckRepairs(self, error) || !LBFollowChangedPlans(self, error)) return NO;
    NSMutableSet<Vehicle *> *vehicles = [NSMutableSet set];
    NSString *vehicleKey = NSStringFromSelector(@selector(vehicle));
    NSMutableSet *objects = [NSMutableSet setWithSet:self.insertedObjects];
    [objects unionSet:self.updatedObjects];
    for (NSManagedObject *object in objects) {
        Event *event = nil;
        if ([object isKindOfClass:[Event class]] && LBChangesWork((Event *)object)) event = (Event *)object;
        /* A service's item added, or changed to another task. */
        if ([object isKindOfClass:[ServiceItem class]]) {
            ServiceItem *item = (ServiceItem *)object;
            NSDictionary *changes = item.changedValues;
            if (item.isInserted || changes[NSStringFromSelector(@selector(task))] || changes[NSStringFromSelector(@selector(service))]) {
                event = item.service;
            }
        }
        if (!event || event.isDeleted) continue;
        if (event.vehicle) [vehicles addObject:event.vehicle];
        /* Moved from another vehicle: that one's too, and those of the
           reminders it closed. */
        id before = event.isInserted ? nil : [event committedValuesForKeys:@[ vehicleKey ]][vehicleKey];
        if ([before isKindOfClass:[Asset class]]) [vehicles addObject:before];
        for (Reminder *reminder in event.reminders) {
            if (reminder.vehicle) [vehicles addObject:reminder.vehicle];
        }
    }
    return [self lb_settleVehicles:vehicles without:nil force:NO error:error];
}

@end

NSString *const LBYesOrNo = @"Yes or no";
NSString *const LBAnyOf = @"Any of";

@implementation NSManagedObject (LBRemoving)
- (NSError *)lb_whyKept { return nil; }
- (void)lb_remove { [self.managedObjectContext deleteObject:self]; }
@end

@implementation ExpenseKind (LBProcedures)
+ (instancetype)lb_newNamed:(NSString *)name inContext:(NSManagedObjectContext *)context {
    ExpenseKind *kind = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([ExpenseKind class]) inManagedObjectContext:context];
    kind.name = name;
    return kind;
}

- (NSError *)lb_whyKept {
    if (!self.isInserted) {
        return LBRefusal([NSString stringWithFormat:@"“%@” is saved: kinds of expense are kept once saved, as others' records may be of them.", self.name]);
    }
    NSUInteger uses = self.expenses.count + self.schedules.count + self.reminders.count;
    if (uses) return LBRefusal([NSString stringWithFormat:@"“%@” is the kind of %lu expenses, schedules or reminders: it stays.", self.name, (unsigned long)uses]);
    return nil;
}
@end

@implementation Checklist (LBProcedures)
+ (instancetype)lb_newNamed:(NSString *)name of:(User *)user inContext:(NSManagedObjectContext *)context {
    Checklist *checklist = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Checklist class]) inManagedObjectContext:context];
    checklist.user = user;
    checklist.checklistName = name;
    return checklist;
}

- (Question *)lb_addQuestion:(NSString *)text {
    Question *question = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Question class])
                                                       inManagedObjectContext:self.managedObjectContext];
    question.position = LBNextOf(self.questions, @"position");
    question.questionText = text;
    question.answerKind = LBYesOrNo;
    question.checklist = self;
    return question;
}

- (NSError *)lb_whyKept {
    NSUInteger uses = self.inspections.count + self.schedules.count + self.reminders.count;
    if (uses) return LBRefusal([NSString stringWithFormat:@"“%@” was gone through, or is planned, %lu times: it stays.", self.checklistName, (unsigned long)uses]);
    return nil;
}

- (void)lb_remove {
    for (Question *question in self.questions) [question lb_remove];
    [super lb_remove];
}
@end

@implementation Question (LBProcedures)
- (Option *)lb_addOption:(NSString *)text {
    Option *option = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Option class]) inManagedObjectContext:self.managedObjectContext];
    option.position = LBNextOf(self.options, @"position");
    option.optionText = text;
    option.question = self;
    return option;
}

- (void)lb_swapPlacesWith:(Question *)other {
    int32_t position = self.position;
    self.position = other.position;
    other.position = position;
}

- (NSError *)lb_whyKept {
    if (self.answers.count) return LBRefusal([NSString stringWithFormat:@"“%@” was answered in %lu inspections: it stays.", self.questionText, (unsigned long)self.answers.count]);
    return nil;
}

- (void)lb_remove {
    for (Option *option in self.options) [option lb_remove];
    [super lb_remove];
}
@end

@implementation Option (LBProcedures)
- (NSError *)lb_whyKept {
    if (self.answers.count) return LBRefusal([NSString stringWithFormat:@"“%@” was chosen in %lu inspections: it stays.", self.optionText, (unsigned long)self.answers.count]);
    return nil;
}
@end

@implementation ExchangeRate (LBProcedures)
+ (instancetype)lb_newTodayInto:(NSString *)currency inContext:(NSManagedObjectContext *)context {
    ExchangeRate *rate = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([ExchangeRate class]) inManagedObjectContext:context];
    rate.date = LBLocalDay([NSDate date]);
    rate.quoteCurrency = currency;
    rate.baseCurrency = [currency isEqualToString:@"EUR"] ? @"USD" : @"EUR";
    rate.factor = [NSDecimalNumber one];
    return rate;
}

- (NSError *)lb_whyKept {
    if (!self.isInserted) return LBRefusal(@"This rate is saved: exchange rates are kept once saved, as costs are counted at them.");
    return nil;
}
@end


@implementation DistanceUnit (LBProcedures)
+ (NSArray<NSString *> *)lb_codesOf:(NSString *)dimension inContext:(NSManagedObjectContext *)context {
    NSPredicate *of = dimension ? [NSPredicate predicateWithFormat:@"dimension == %@", dimension] : nil;
    NSArray *order = @[ [NSSortDescriptor sortDescriptorWithKey:@"dimension" ascending:YES], [NSSortDescriptor sortDescriptorWithKey:@"code" ascending:YES] ];
    NSMutableArray *codes = [NSMutableArray array];
    for (DistanceUnit *unit in [self lb_where:of sortedBy:order inContext:context error:NULL]) {
        if (unit.code) [codes addObject:unit.code];
    }
    return codes;
}
@end
