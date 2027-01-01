#import "LBOrdersChange.h"
#import "LBDisplay.h"
#import "LBMaintenance.h"
#import "LBPlaces.h"
#import "LBProcedures.h"

@implementation LBOrdersChange {
    User *_user;
}

- (instancetype)initWithOrders:(NSArray<Service *> *)orders by:(User *)user {
    self = [super init];
    if (!self) return nil;
    _orders = [orders copy];
    _user = user;
    NSSet *days = [NSSet setWithArray:[orders valueForKey:@"plannedDate"]];
    if (days.count == 1 && days.anyObject != (id)[NSNull null]) _date = days.anyObject;
    NSSet *people = [NSSet setWithArray:[orders valueForKey:@"assignee"]];
    if (people.count == 1 && people.anyObject != (id)[NSNull null]) _assignee = people.anyObject;
    return self;
}

+ (NSString *)problemWithOrders:(NSArray<Service *> *)orders by:(User *)user {
    if (!orders.count) return @"Choose the work orders.";
    for (Service *order in orders) {
        if (!order.lb_isOpenWorkOrder) return [NSString stringWithFormat:@"“%@” is done with.", order.lbOrderTitle];
        if (![order lb_isKeptBy:user]) return [NSString stringWithFormat:@"“%@” is not yours to change.", order.lbOrderTitle];
    }
    return nil;
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingSummary {
    return [NSSet setWithObjects:@"changesDate", @"date", @"changesAssignee", @"assignee", nil];
}

+ (NSSet<NSString *> *)keyPathsForValuesAffectingCanApply {
    return [self keyPathsForValuesAffectingSummary];
}

- (NSArray<User *> *)assignees {
    NSMutableArray<User *> *common = [self.orders.firstObject.lb_assignees mutableCopy] ?: [NSMutableArray array];
    for (Service *order in self.orders) {
        NSArray<User *> *theirs = order.lb_assignees;
        [common filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(User *person, NSDictionary *bindings) {
            return [theirs containsObject:person];
        }]];
    }
    return common;
}

- (NSString *)problem {
    NSString *why = [LBOrdersChange problemWithOrders:self.orders by:_user];
    if (why) return why;
    if (!self.changesDate && !self.changesAssignee) return @"Choose what to change: the day, the person, or both.";
    if (self.changesDate && !self.date) return @"Say which day.";
    if (self.changesAssignee && self.assignee && ![self.assignees containsObject:self.assignee])
        return [NSString stringWithFormat:@"%@ can't be assigned to all of them.", self.assignee.lbTitle];
    return nil;
}

- (BOOL)canApply {
    return self.problem == nil;
}

- (NSString *)summary {
    NSString *problem = self.problem;
    if (problem) return problem;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.changesDate) [parts addObject:[@"planned for " stringByAppendingString:LBDayText(self.date) ?: @""]];
    if (self.changesAssignee) [parts addObject:self.assignee ? [@"assigned to " stringByAppendingString:self.assignee.lbTitle] : @"assigned to nobody"];
    return [NSString stringWithFormat:@"%lu work order%@: %@.", (unsigned long)self.orders.count, self.orders.count == 1 ? @"" : @"s",
                                      [parts componentsJoinedByString:@", "]];
}

- (NSArray<Service *> *)apply {
    if (!self.canApply) return @[];
    NSMutableArray<Service *> *planned = [NSMutableArray array];
    for (Service *order in self.orders) {
        if (self.changesAssignee) order.assignee = self.assignee;
        if (!self.changesDate) continue;
        order.plannedDate = self.date;
        if (![order.workState isEqualToString:LBWorkDraft]) continue;
        order.workState = LBWorkPlanned;
        [planned addObject:order];
    }
    return planned;
}

@end
