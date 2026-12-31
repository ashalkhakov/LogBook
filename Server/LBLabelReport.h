// The labels as the server prints them: the report Label.rdl (beside the
// server; RDLDesigner edits it) rendered by RDLKit, a page a label, at the
// size and resolution of the printer's labels. The report is laid out for
// one size and fitted to another, its shape kept, in the middle.

#pragma once
#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// What a label says.
@interface LBLabelText : NSObject
+ (instancetype)textWithCode:(NSString *)code title:(NSString *)title detail:(NSString *)detail;
@property (nonatomic, readonly, copy) NSString *code;
@property (nonatomic, readonly, copy) NSString *title;
@property (nonatomic, readonly, copy) NSString *detail;
@end

@interface LBLabelReport : NSObject
- (instancetype)initWithURL:(NSURL *)url NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
// The PDF of the labels, in order; nil, and why: no report, or one that
// cannot be rendered. One at a time: AppKit draws it.
- (nullable NSData *)PDFOfLabels:(NSArray<LBLabelText *> *)labels
                           width:(double)millimetresWide
                          height:(double)millimetresHigh
                     dotsPerInch:(NSInteger)dotsPerInch
                           error:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
