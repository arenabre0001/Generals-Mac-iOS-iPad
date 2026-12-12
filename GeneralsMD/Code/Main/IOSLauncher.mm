//
// GeneralsX iOS native launcher.
// Provides folder selection through the iOS Files document picker.
// The selected folder remains security-scoped while the game engine runs.
//

#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <Foundation/Foundation.h>
#include <CoreFoundation/CoreFoundation.h>
#include <cstring>

static NSURL *GXActiveSecurityScopedFolder = nil;

@interface GXIOSLauncherViewController : UIViewController <UIDocumentPickerDelegate>
@property(nonatomic, assign) BOOL finished;
@property(nonatomic, assign) BOOL didLaunch;
@property(nonatomic, assign) NSInteger activeMode; // 0 = Generals, 1 = Zero Hour
@property(nonatomic, assign) NSInteger pickerMode;
@property(nonatomic, strong) UILabel *baseFolderLabel;
@property(nonatomic, strong) UILabel *zeroHourFolderLabel;
@property(nonatomic, strong) UILabel *modStatusLabel;
@property(nonatomic, copy) NSString *selectedPath;
@property(nonatomic, assign) NSInteger selectedMode;
@end

@implementation GXIOSLauncherViewController

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.035 green:0.055 blue:0.10 alpha:1.0];
    self.activeMode = 1;
    self.pickerMode = 1;

    UILabel *title = [[UILabel alloc] init];
    title.text = @"GENERALS X";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightHeavy];
    title.textAlignment = NSTextAlignmentCenter;

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.text = @"iOS GAME LAUNCHER";
    subtitle.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    subtitle.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    subtitle.textAlignment = NSTextAlignmentCenter;

    UIButton *baseButton = [self makeButton:@"Open Base Game" action:@selector(openBaseGame)];
    self.baseFolderLabel = [self makeInfoLabel:@"No Generals folder selected"];

    UIButton *zeroButton = [self makeButton:@"Open File Game (ZH)" action:@selector(openZeroHour)];
    self.zeroHourFolderLabel = [self makeInfoLabel:@"No Zero Hour folder selected"];

    self.modStatusLabel = [self makeInfoLabel:@"BIG archives: not scanned yet"];
    self.modStatusLabel.textAlignment = NSTextAlignmentCenter;

    UIButton *playButton = [self makeButton:@"▶  PLAY" action:@selector(playGame)];
    playButton.titleLabel.font = [UIFont systemFontOfSize:23 weight:UIFontWeightBold];
    playButton.backgroundColor = [UIColor colorWithRed:0.12 green:0.48 blue:0.29 alpha:1.0];

    UIButton *cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [cancelButton setTitle:@"Cancel" forState:UIControlStateNormal];
    [cancelButton setTitleColor:[UIColor colorWithWhite:0.75 alpha:1.0] forState:UIControlStateNormal];
    [cancelButton addTarget:self action:@selector(cancelLauncher) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
        title, subtitle, baseButton, self.baseFolderLabel,
        zeroButton, self.zeroHourFolderLabel, self.modStatusLabel,
        playButton, cancelButton
    ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentFill;
    stack.spacing = 12;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];

    NSLayoutConstraint *responsiveWidth =
        [stack.widthAnchor constraintEqualToAnchor:self.view.widthAnchor multiplier:0.72];
    responsiveWidth.priority = UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [stack.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],
        [stack.widthAnchor constraintLessThanOrEqualToConstant:520],
        responsiveWidth,
        [baseButton.heightAnchor constraintEqualToConstant:54],
        [zeroButton.heightAnchor constraintEqualToConstant:54],
        [playButton.heightAnchor constraintEqualToConstant:62]
    ]];
    // Keep the responsive width constraint from conflicting with the iPad's
    // maximum launcher width on wide landscape displays.
    stack.constraints.lastObject.priority = UILayoutPriorityDefaultHigh;

    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *baseName = [defaults stringForKey:@"GXBaseGameFolderName"];
    NSString *zhName = [defaults stringForKey:@"GXZeroHourFolderName"];
    if (baseName.length) self.baseFolderLabel.text = [NSString stringWithFormat:@"Selected: %@", baseName];
    if (zhName.length) self.zeroHourFolderLabel.text = [NSString stringWithFormat:@"Selected: %@", zhName];
}

- (UIButton *)makeButton:(NSString *)title action:(SEL)action
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
    configuration.title = title;
    configuration.baseBackgroundColor = [UIColor colorWithRed:0.12 green:0.25 blue:0.43 alpha:1.0];
    configuration.baseForegroundColor = UIColor.whiteColor;
    configuration.cornerStyle = UIButtonConfigurationCornerStyleLarge;
    button.configuration = configuration;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UILabel *)makeInfoLabel:(NSString *)text
{
    UILabel *label = [[UILabel alloc] init];
    label.text = text;
    label.textColor = [UIColor colorWithWhite:0.78 alpha:1.0];
    label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 2;
    return label;
}

- (void)openBaseGame
{
    self.pickerMode = 0;
    [self presentFolderPicker];
}

- (void)openZeroHour
{
    self.pickerMode = 1;
    [self presentFolderPicker];
}

- (void)presentFolderPicker
{
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    picker.delegate = self;
    picker.modalPresentationStyle = UIModalPresentationFormSheet;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
 didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls
{
    NSURL *folderURL = urls.firstObject;
    if (!folderURL) return;

    BOOL accessGranted = [folderURL startAccessingSecurityScopedResource];
    NSError *bookmarkError = nil;
    NSData *bookmark = [folderURL bookmarkDataWithOptions:0
                         includingResourceValuesForKeys:nil
                                          relativeToURL:nil
                                                  error:&bookmarkError];
    if (!bookmark) {
        if (accessGranted) [folderURL stopAccessingSecurityScopedResource];
        [self showMessage:@"Folder access could not be saved" detail:bookmarkError.localizedDescription ?: @"Please select the folder again."];
        return;
    }

    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *name = folderURL.lastPathComponent ?: @"Game folder";
    if (self.pickerMode == 0) {
        [defaults setObject:bookmark forKey:@"GXBaseGameFolderBookmark"];
        [defaults setObject:name forKey:@"GXBaseGameFolderName"];
        self.baseFolderLabel.text = [NSString stringWithFormat:@"Selected: %@", name];
    } else {
        [defaults setObject:bookmark forKey:@"GXZeroHourFolderBookmark"];
        [defaults setObject:name forKey:@"GXZeroHourFolderName"];
        self.zeroHourFolderLabel.text = [NSString stringWithFormat:@"Selected: %@", name];
    }
    [defaults synchronize];

    self.activeMode = self.pickerMode;
    NSUInteger bigCount = [self countBigArchivesInFolder:folderURL];
    self.modStatusLabel.text = [NSString stringWithFormat:@"BIG archives detected: %lu (mod candidates; not auto-enabled)", (unsigned long)bigCount];

    if (accessGranted) [folderURL stopAccessingSecurityScopedResource];
}

- (NSUInteger)countBigArchivesInFolder:(NSURL *)folderURL
{
    NSDirectoryEnumerator *enumerator =
        [[NSFileManager defaultManager] enumeratorAtURL:folderURL
                            includingPropertiesForKeys:@[NSURLIsRegularFileKey]
                                               options:NSDirectoryEnumerationSkipsHiddenFiles
                                          errorHandler:^BOOL(NSURL *url, NSError *error) {
            return YES;
        }];
    NSUInteger count = 0;
    for (NSURL *url in enumerator) {
        if ([[url.pathExtension lowercaseString] isEqualToString:@"big"]) {
            count++;
            if (count >= 5000) break;
        }
    }
    return count;
}

- (void)playGame
{
    // The current experimental IPA contains the Zero Hour engine only.
    if (self.activeMode == 0) {
        [self showMessage:@"Base Game engine not included yet"
                   detail:@"The folder picker is ready, but this test build currently packages the Zero Hour engine. Base Game engine support is a separate build step."];
        return;
    }

    NSData *bookmark = [NSUserDefaults.standardUserDefaults dataForKey:@"GXZeroHourFolderBookmark"];
    if (!bookmark) {
        [self showMessage:@"Select Zero Hour first" detail:@"Tap Open File Game (ZH) and choose its installation folder in Files."];
        return;
    }

    BOOL stale = NO;
    NSError *resolveError = nil;
    NSURL *folderURL = [NSURL URLByResolvingBookmarkData:bookmark
                                                 options:0
                                           relativeToURL:nil
                                     bookmarkDataIsStale:&stale
                                                   error:&resolveError];
    if (!folderURL || ![folderURL startAccessingSecurityScopedResource]) {
        [self showMessage:@"Cannot access Zero Hour folder"
                   detail:resolveError.localizedDescription ?: @"Please select the folder again in Files."];
        return;
    }

    if (stale) {
        NSError *refreshError = nil;
        NSData *updated = [folderURL bookmarkDataWithOptions:0
                              includingResourceValuesForKeys:nil
                                               relativeToURL:nil
                                                       error:&refreshError];
        if (updated) [NSUserDefaults.standardUserDefaults setObject:updated forKey:@"GXZeroHourFolderBookmark"];
    }

    GXActiveSecurityScopedFolder = folderURL;
    self.selectedPath = folderURL.path;
    self.selectedMode = 1;
    self.didLaunch = YES;
    [self dismissViewControllerAnimated:YES completion:^{
        self.finished = YES;
    }];
}

- (void)cancelLauncher
{
    [self dismissViewControllerAnimated:YES completion:^{
        self.finished = YES;
    }];
}

- (void)showMessage:(NSString *)title detail:(NSString *)detail
{
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                   message:detail
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

extern "C" int GXIOSShowLauncher(void *uiWindow,
                                  char *outPath,
                                  size_t outPathSize,
                                  int *outMode)
{
    if (!uiWindow || !outPath || outPathSize == 0 || !outMode) return 0;

    __block GXIOSLauncherViewController *launcher = nil;
    void (^presentAndWait)(void) = ^{
        UIWindow *window = (__bridge UIWindow *)uiWindow;
        UIViewController *presenter = window.rootViewController;
        while (presenter.presentedViewController) {
            presenter = presenter.presentedViewController;
        }
        if (!presenter) return;

        launcher = [[GXIOSLauncherViewController alloc] init];
        launcher.modalPresentationStyle = UIModalPresentationFullScreen;
        [presenter presentViewController:launcher animated:NO completion:nil];

        while (!launcher.finished) {
            @autoreleasepool {
                [[NSRunLoop mainRunLoop] runMode:NSDefaultRunLoopMode
                                      beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
            }
        }
    };

    if ([NSThread isMainThread]) {
        presentAndWait();
    } else {
        dispatch_sync(dispatch_get_main_queue(), presentAndWait);
    }

    if (!launcher || !launcher.didLaunch || launcher.selectedPath.length == 0) return 0;
    const char *path = launcher.selectedPath.fileSystemRepresentation;
    if (!path || strlcpy(outPath, path, outPathSize) >= outPathSize) return 0;
    *outMode = (int)launcher.selectedMode;
    return 1;
}
