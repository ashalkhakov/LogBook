// A queue of a print server (CUPS), at its address: PDFs sent to it by IPP
// (RFC 8010, 8011), as any printing client sends them, so that the print
// server makes of them what its printer takes. No library of CUPS's: a job
// is one HTTP POST.
//
// An address is the queue's, as CUPS shows it: ipp://192.168.1.5/printers/ZP888
// (http:// is the same; ipps:// and https:// are encrypted; port 631 where
// none is said). The server connects only where its own settings allow
// (LB_PRINTERS), as whoever sets a printer up is a user: else they could
// have it reach other machines on its network.

#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// The queues allowed, as the setting has them: addresses, or a print
// server's host (host:port) for each of its queues; by commas or spaces.
@interface LBPrintAllowance : NSObject
- (instancetype)initWithSetting:(nullable NSString *)setting;
@property (nonatomic, readonly) BOOL allowsNone;
- (BOOL)allows:(NSURL *)url;
@end

@interface LBPrintQueue : NSObject
// The queue at the address; nil, and why, for an address of none, or one
// not allowed.
+ (nullable instancetype)queueAt:(nullable NSString *)address allowed:(LBPrintAllowance *)allowance error:(NSError **)error;
// Where it is asked over HTTP; what it is called in the request.
@property (nonatomic, readonly, copy) NSURL *url;
@property (nonatomic, readonly, copy) NSString *printerURI;
// A PDF of pages so wide and high printed, unscaled: NO, and why, where
// the print server does not answer or refuses it.
- (BOOL)printPDF:(NSData *)pdf named:(NSString *)jobName width:(double)millimetresWide height:(double)millimetresHigh error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
