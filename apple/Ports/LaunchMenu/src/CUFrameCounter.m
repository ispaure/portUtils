#import "CUFrameCounter.h"
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#include <stdatomic.h>

static const double Interval = 0.5;   // seconds between two readings
static _Atomic unsigned frames;
static _Atomic bool visible;
static _Atomic double since;
static UILabel *label;                // main thread
static id observer;

static void Update(void) {
    const BOOL on = label.superview && CUFrameCounterEnabled();
    label.hidden = !on;
    if (on == atomic_load(&visible)) return;
    label.text = @" – fps ";
    atomic_store(&frames, 0);
    atomic_store(&since, CACurrentMediaTime());
    atomic_store(&visible, on);
}

void CUFrameCounterFrame(void) {
    const unsigned count = atomic_fetch_add_explicit(&frames, 1, memory_order_relaxed) + 1;
    if (!atomic_load_explicit(&visible, memory_order_relaxed)) return;
    const double now = CACurrentMediaTime();
    double start = atomic_load(&since);
    // Of several presenting threads, one takes the reading.
    if (now - start < Interval || !atomic_compare_exchange_strong(&since, &start, now)) return;
    atomic_fetch_sub(&frames, count);
    const int rate = CUFrameCounterRate(count, now - start);
    dispatch_async(dispatch_get_main_queue(), ^{ label.text = [NSString stringWithFormat:@" %d fps ", rate]; });
}

UIView *CUFrameCounterShow(UIView *host) {
    [label removeFromSuperview];
    if (!host) {
        Update();
        return nil;
    }
    if (!label) {
        label = [UILabel new];
        label.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
        label.textColor = UIColor.whiteColor;
        label.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
        label.layer.cornerRadius = 5;
        label.clipsToBounds = YES;
        label.userInteractionEnabled = NO;
        label.isAccessibilityElement = NO;   // a number that changes twice a second
        label.translatesAutoresizingMaskIntoConstraints = NO;
    }
    if (!observer)
        observer = [NSNotificationCenter.defaultCenter addObserverForName:CUFrameCounterDidChangeNotification object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                (void)note;
                Update();
            }];
    [host addSubview:label];
    NSArray<NSLayoutConstraint *> *place = @[
        [label.topAnchor constraintEqualToAnchor:host.safeAreaLayoutGuide.topAnchor constant:4],
        [NSLayoutConstraint constraintWithItem:label attribute:NSLayoutAttributeCenterX relatedBy:NSLayoutRelationEqual
                                        toItem:host attribute:NSLayoutAttributeCenterX multiplier:0.6 constant:0],
    ];
    for (NSLayoutConstraint *constraint in place) constraint.priority = UILayoutPriorityDefaultHigh;   // an app's own win
    [NSLayoutConstraint activateConstraints:place];
    Update();
    return label;
}
