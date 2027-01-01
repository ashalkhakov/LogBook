#import "LBWorkRequests.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBProcedures.h"
#import "Answer+CoreDataClass.h"
#import "Asset+CoreDataClass.h"
#import "Inspection+CoreDataClass.h"
#import "MaintenanceType+CoreDataClass.h"
#import "Question+CoreDataClass.h"
#import "User+CoreDataClass.h"

static NSString *const LBUrgent = @"Urgent";
static NSString *const LBNormal = @"Normal";

@implementation WorkRequest (LBWorkRequests)

+ (WorkRequest *)lb_newOfAsset:(Asset *)asset by:(User *)user inContext:(NSManagedObjectContext *)context {
    WorkRequest *request = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([WorkRequest class]) inManagedObjectContext:context];
    request.id = [NSUUID UUID];
    request.vehicle = asset;
    request.enteredBy = user;
    request.requestedBy = user;
    request.requestedAt = [NSDate date];
    request.priority = LBNormal;
    return request;
}

- (NSDictionary<NSString *, NSString *> *)lb_given {
    NSISO8601DateFormatter *moments = [[NSISO8601DateFormatter alloc] init];
    return @{ @"enteredBy": self.enteredBy.email ?: @"", @"requestedBy": self.requestedBy.email ?: @"",
              @"requestedAt": self.requestedAt ? [moments stringFromDate:self.requestedAt] : @"" };
}

+ (NSArray<NSString *> *)lb_priorities {
    return @[ LBUrgent, @"High", LBNormal, @"Low" ];
}

- (BOOL)lb_isOpen {
    return !self.turnedDownOn && !self.service;
}

- (BOOL)lb_isDecidedBy:(User *)user {
    return user && self.vehicle.owner == user;
}

- (NSString *)decidedAlready {
    return self.service ? @"A work order was made of it already." : @"It was turned down: ask again first.";
}

- (BOOL)lb_turnDown:(NSError **)error {
    if (!self.lb_isOpen) return LBFail(error, [self decidedAlready]);
    self.turnedDownOn = LBLocalDay([NSDate date]);
    return YES;
}

- (BOOL)lb_askAgain:(NSError **)error {
    if (!self.turnedDownOn) return LBFail(error, @"It was not turned down.");
    self.turnedDownOn = nil;
    return YES;
}

- (Service *)lb_newOrderBy:(User *)user error:(NSError **)error {
    if (!self.lb_isOpen || !self.vehicle) {
        LBFail(error, self.lb_isOpen ? @"It is of no asset." : [self decidedAlready]);
        return nil;
    }
    Service *order = [Service lb_newDraftOfAsset:self.vehicle by:user];
    order.workRequest = self;
    order.title = self.title;
    order.note = self.note;
    NSString *type = self.answer ? LBPreventiveConditionBased : [self.priority isEqualToString:LBUrgent] ? LBCorrectiveImmediate : LBCorrectiveDeferred;
    order.maintenanceType = [MaintenanceType lb_named:type inContext:self.managedObjectContext] ?: order.maintenanceType;
    return order;
}

- (NSString *)lbTitle {
    return self.title ?: @"";
}

- (NSString *)lbAssetText {
    return self.vehicle.lbTitle ?: @"";
}

- (NSString *)lbPriorityText {
    return self.priority ?: LBNormal;
}

- (NSString *)lbAskedText {
    return self.requestedAt ? LBDayText(LBLocalDay(self.requestedAt)) ?: @"" : @"";
}

- (NSString *)lbAskedByText {
    return self.requestedBy.lbTitle ?: @"";
}

- (NSString *)lbStateText {
    if (self.service) return [@"Ordered: " stringByAppendingString:self.service.lbStateText];
    return self.turnedDownOn ? [@"Turned down " stringByAppendingString:LBDayText(self.turnedDownOn) ?: @""] : @"Open";
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingLbStateText {
    return [NSSet setWithObjects:@"service.workState", @"turnedDownOn", nil];
}

- (NSString *)lbOriginText {
    if (!self.answer) return @"Asked by hand";
    NSString *asked = self.answer.question.questionText;
    return asked.length ? [@"Inspection: " stringByAppendingString:asked] : @"Inspection";
}

- (NSString *)lbNoteText {
    return self.note ?: @"";
}

+ (NSArray<WorkRequest *> *)lb_ofAssets:(NSArray<Asset *> *)assets filter:(LBRequestFilter)filter {
    NSMutableArray<WorkRequest *> *requests = [NSMutableArray array];
    for (Asset *asset in assets) {
        for (Record *record in asset.records) {
            if (![record isKindOfClass:[WorkRequest class]] || record.isDeleted || record.isInserted) continue;
            WorkRequest *request = (WorkRequest *)record;
            if (filter == LBRequestsAll || request.lb_isOpen == (filter == LBRequestsOpen)) [requests addObject:request];
        }
    }
    NSArray<NSString *> *priorities = [self lb_priorities];
    return [requests sortedArrayUsingComparator:^NSComparisonResult(WorkRequest *a, WorkRequest *b) {
        if (a.lb_isOpen != b.lb_isOpen) return a.lb_isOpen ? NSOrderedAscending : NSOrderedDescending;
        NSDate *whenA = a.requestedAt ?: [NSDate distantPast], *whenB = b.requestedAt ?: [NSDate distantPast];
        if (!a.lb_isOpen) return [whenB compare:whenA];
        NSUInteger atA = [priorities indexOfObject:a.lbPriorityText], atB = [priorities indexOfObject:b.lbPriorityText];
        if (atA != atB) return atA < atB ? NSOrderedAscending : NSOrderedDescending;
        return [whenA compare:whenB];
    }];
}

@end
