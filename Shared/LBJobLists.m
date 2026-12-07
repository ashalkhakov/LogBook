#import "LBJobLists.h"
#import "LBMaintenance.h"
#import "LBProcedures.h"
#import "LBDisplay.h"
#import "LBPlaceLists.h"
#import "Asset+CoreDataClass.h"
#import "StockUnit+CoreDataClass.h"

NSString * const LBJobDraft = @"Draft";
NSString * const LBJobPlanned = @"Planned";
NSString * const LBJobDone = @"Done";

@implementation Job (LBJobLists)

+ (Job *)lb_newEnteredBy:(User *)user inContext:(NSManagedObjectContext *)context {
    Job *job = [NSEntityDescription insertNewObjectForEntityForName:NSStringFromClass([Job class]) inManagedObjectContext:context];
    job.id = [NSUUID UUID];
    job.enteredBy = user;
    job.maintenanceType = [MaintenanceType lb_defaultInContext:context];
    return job;
}

- (NSString *)lbTitle {
    return self.title ?: @"";
}

- (NSString *)lbStateText {
    NSArray<Service *> *orders = self.lbOrders;
    if (orders.count) {
        BOOL finished = YES;
        for (Service *order in orders) finished = finished && order.lb_isFinishedWorkOrder;
        if (finished) return LBJobDone;
    }
    return self.plannedDate ? LBJobPlanned : LBJobDraft;
}

- (NSString *)lbPlannedText {
    return LBDayText(self.plannedDate) ?: @"";
}

- (NSArray<Service *> *)lbOrders {
    return [self.services.allObjects sortedArrayUsingComparator:^NSComparisonResult(Service *a, Service *b) {
        return [a.lbAssetText localizedStandardCompare:b.lbAssetText];
    }];
}

- (Service *)lbOrderTagged:(NSString *)tag {
    if (!tag.length) return nil;
    for (Service *order in self.services) {
        if (!order.isDeleted && [order.vehicle.stockUnit.assetTag isEqualToString:tag]) return order;
    }
    return nil;
}

+ (NSArray<Job *> *)lbOpenJobsOfAssets:(NSArray *)assets {
    NSMutableSet<Job *> *jobs = [NSMutableSet set];
    for (Asset *asset in assets) {
        for (Record *record in asset.records) {
            if (![record isKindOfClass:[Service class]]) continue;
            Job *job = ((Service *)record).job;
            if (job && !job.isDeleted && ![job.lbStateText isEqualToString:LBJobDone]) [jobs addObject:job];
        }
    }
    return [jobs.allObjects sortedArrayUsingComparator:^NSComparisonResult(Job *a, Job *b) {
        if (a.plannedDate && b.plannedDate && ![a.plannedDate isEqualToDate:b.plannedDate]) return [a.plannedDate compare:b.plannedDate];
        if (!a.plannedDate != !b.plannedDate) return a.plannedDate ? NSOrderedAscending : NSOrderedDescending;
        return [a.lbTitle localizedStandardCompare:b.lbTitle];
    }];
}

- (NSString *)lbProgressText {
    NSUInteger finished = 0;
    for (Service *order in self.services) if (order.lb_isFinishedWorkOrder) finished++;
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
