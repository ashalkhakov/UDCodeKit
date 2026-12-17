/*---------------------------------------------------------------------------------------------
 *  UDPlistKeyInfo.h
 *
 *  What is known of an item: a description of its key (GNUstep's defaults,
 *  an app's Info.plist), and hints (a YES kept as text, a value listed twice
 *  in an array, a key set again later in its dictionary), each with its fix.
 *
 *  After PEKeyInfo of Plist Editor (nu-gap/PlistEditor), BSD-2-Clause,
 *  Copyright (c) 2026 Joseph Maloney.
 *--------------------------------------------------------------------------------------------*/

#import <Foundation/Foundation.h>
#import "UDPlistSource.h"

NS_ASSUME_NONNULL_BEGIN

/// A note or a warning about one item.
@interface UDPlistIssue : NSObject
@property (nonatomic, copy, readonly) NSString *text;
/// Its fix's button's title; nil: it has none.
@property (nonatomic, copy, readonly, nullable) NSString *fixTitle;
/// A note, not a warning.
@property (nonatomic, readonly, getter=isNote) BOOL note;
/// Its fix made in @a source.
- (void)fixInSource:(id<UDPlistSource>)source;
@end

@interface UDPlistKeyInfo : NSObject
/// The description of @a item's key, or of its array's; nil: none known.
+ (nullable NSString *)descriptionOfItem:(UDPlistItem *)item;
+ (NSArray<UDPlistIssue *> *)issuesOfItem:(UDPlistItem *)item;
/// Whether one of its issues is a warning.
+ (BOOL)itemHasWarning:(UDPlistItem *)item;
@end

NS_ASSUME_NONNULL_END
