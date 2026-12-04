#import "LBJobLists.h"
#import "LBProcedures.h"
#import "LBDisplay.h"
#import "LBPlaceLists.h"
#import "Asset+CoreDataClass.h"

NSString * const LBJobDraft = @"Draft";
NSString * const LBJobPlanned = @"Planned";
NSString * const LBJobDone = @"Done";

static BOOL LBOrderFinished(Service *order) {
    NSString *state = order.workState;
    return [state isEqualToString:LBWorkDone] || [state isEqualToString:LBWorkClosed] || [state isEqualToString:LBWorkCancelled];
}

@implementation Job (LBJobLists)

- (NSString *)lbTitle {
    return self.title ?: @"";
}

- (NSString *)lbStateText {
    NSArray<Service *> *orders = self.lbOrders;
    if (orders.count) {
        BOOL finished = YES;
        for (Service *order in orders) finished = finished && LBOrderFinished(order);
        if (finished) return LBJobDone;
    }
    return self.plannedDate ? LBJobPlanned : LBJobDraft;
}

- (NSArray<Service *> *)lbOrders {
    return [self.services.allObjects sortedArrayUsingComparator:^NSComparisonResult(Service *a, Service *b) {
        return [a.lbAssetText localizedStandardCompare:b.lbAssetText];
    }];
}

- (NSString *)lbProgressText {
    NSUInteger finished = 0;
    for (Service *order in self.services) if (LBOrderFinished(order)) finished++;
    return [NSString stringWithFormat:@"%lu of %lu done", (unsigned long)finished, (unsigned long)self.services.count];
}

@end

@implementation Service (LBJobLists)

- (NSString *)lbAssetText {
    return self.vehicle.lbTitle ?: @"";
}

- (NSString *)lbAreaText {
    return self.vehicle.lbPlaceText ?: @"";
}

@end
