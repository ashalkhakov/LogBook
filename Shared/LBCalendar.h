// A vehicle's days, or several vehicles' together, as a calendar shows
// them (docs/PROCESSES.md 12): their reminders, done (by what, whose; late
// or not), cancelled, open (due, overdue) and planned (worked out,
// estimated where by distance); their work orders not done yet, on the
// days they are planned for; and their records, each on its day. Days are
// the model's, UTC days.

#pragma once
#import <Foundation/Foundation.h>
#import "Service+CoreDataClass.h"
#import "Vehicle+CoreDataClass.h"

@class Schedule;

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, LBCalendarKind) {
    LBCalendarDone,
    LBCalendarCancelled,
    LBCalendarOpen,
    LBCalendarOverdue,
    LBCalendarPlanned,
    LBCalendarWorkOrder,
    LBCalendarRecord,
};

@interface LBCalendarEntry : NSObject
// The day it falls on, a model day.
@property (nonatomic, readonly) NSDate *day;
// When on it, for what happened at a time (an event, a reminder done by
// one); nil for what is of the whole day (due, planned, cancelled).
@property (nonatomic, readonly, nullable) NSDate *moment;
@property (nonatomic, readonly) LBCalendarKind kind;
// "Done", "Cancelled", "Open", "Overdue", "Planned", "Work order", or the
// record's kind.
@property (nonatomic, readonly) NSString *kindText;
// What: the reminder's work, the work order's, the record's kind.
@property (nonatomic, readonly) NSString *title;
// The rest, said short: "by Service, Anna; late", "at 164000 km, estimated".
@property (nonatomic, readonly) NSString *detail;
// Its day estimated from a distance.
@property (nonatomic, readonly) BOOL estimated;
// The reminder or record; nil for one planned.
@property (nonatomic, readonly, nullable) id object;
// The schedule it is of: a reminder's, or the one that plans it.
@property (nonatomic, readonly, nullable) Schedule *schedule;
// Whose: the vehicle, and what it is called.
@property (nonatomic, readonly) Vehicle *vehicle;
// Its vehicle's name; a work order at a place's, the place's path.
@property (nonatomic, readonly) NSString *vehicleTitle;
// The day said short, for a list: "2/28/27".
@property (nonatomic, readonly) NSString *dayText;
@end

@interface LBCalendar : NSObject
// The vehicle's entries on the days from the first up to (not including)
// the last, by day, reminders before records; as of now (what is overdue,
// what is planned, how far the vehicle goes a day).
+ (NSArray<LBCalendarEntry *> *)entriesOfVehicle:(nullable Vehicle *)vehicle from:(NSDate *)from to:(NSDate *)to asOf:(NSDate *)now;
// Several vehicles' entries together, as one's are: by day, then by
// vehicle on the same day.
+ (NSArray<LBCalendarEntry *> *)entriesOfVehicles:(NSArray<Vehicle *> *)vehicles from:(NSDate *)from to:(NSDate *)to asOf:(NSDate *)now;
// Those and the work orders at places not done yet, each on the day it is
// planned for, its place where an asset's name is (docs/CSDP.md, Work at a
// place): together, as one's are. Of several assets, a job's orders on a
// day are one entry, the job ("0 of 20 done"; its object the job).
+ (NSArray<LBCalendarEntry *> *)entriesOfVehicles:(NSArray<Vehicle *> *)vehicles placeWork:(NSArray<Service *> *)work from:(NSDate *)from
                                               to:(NSDate *)to asOf:(NSDate *)now;
@end

NS_ASSUME_NONNULL_END
