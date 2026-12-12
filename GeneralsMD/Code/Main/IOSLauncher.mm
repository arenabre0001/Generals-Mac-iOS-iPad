#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <SDL3/SDL.h>
#import <CoreFoundation/CoreFoundation.h>
#include <cstdlib>
#include <cstring>

static NSString * const kBaseKey = @"GeneralsIOS.BaseFolderBookmark";
static NSString * const kZHKey = @"GeneralsIOS.ZHFolderBookmark";
static NSMutableArray<NSURL *> *g_accessURLs;
static id<UIDocumentPickerDelegate> g_pickerDelegate;

@interface GeneralsFolderPickerDelegate : NSObject <UIDocumentPickerDelegate>
@property(nonatomic, copy) void (^completion)(NSURL *);
@property(nonatomic, copy) void (^diagnostic)(NSString *);
@end
@implementation GeneralsFolderPickerDelegate
- (void)finishPicker:(UIDocumentPickerViewController *)picker selectedURL:(NSURL *)url {
    void (^completion)(NSURL *) = self.completion;
    self.completion = nil;

    // Log delegate delivery so a device log can distinguish a missing
    // callback from a failed dismissal.
    NSLog(@"[GeneralsLauncher] Document picker callback: %@",
          url ? url.absoluteString : @"cancelled");
    if (self.diagnostic) {
        self.diagnostic(url
            ? [NSString stringWithFormat:@"DIAGNOSTIK: CALLBACK DITERIMA — %@", url.lastPathComponent ?: @"folder"]
            : @"DIAGNOSTIK: CALLBACK PEMBATALAN DITERIMA.");
    }

    // Dismiss the document picker itself, not the launcher/presenter.
    // Process the selected URL only after UIKit completes the dismissal.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (picker.presentingViewController) {
            [picker dismissViewControllerAnimated:YES completion:^{
                NSLog(@"[GeneralsLauncher] Document picker dismissal completed.");
                if (completion) completion(url);
            }];
        } else {
            NSLog(@"[GeneralsLauncher] Picker has no presenting view controller.");
            if (completion) completion(url);
        }
    });
}
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSLog(@"[GeneralsLauncher] didPickDocumentsAtURLs count=%lu", (unsigned long)urls.count);
    [self finishPicker:c selectedURL:urls.firstObject];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)c {
    NSLog(@"[GeneralsLauncher] documentPickerWasCancelled");
    [self finishPicker:c selectedURL:nil];
}
@end

static NSString *SaveDirectory(void) {
    NSURL *u = [[[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask] firstObject];
    u = [[u URLByAppendingPathComponent:@"GeneralsX" isDirectory:YES] URLByAppendingPathComponent:@"GeneralsZH" isDirectory:YES];
    u = [[u URLByAppendingPathComponent:@"Save" isDirectory:YES] standardizedURL];
    [[NSFileManager defaultManager] createDirectoryAtURL:u withIntermediateDirectories:YES attributes:nil error:nil];
    return u.path ?: @"";
}
static BOOL HasBIG(NSURL *folder) {
    NSDirectoryEnumerator *it = [[NSFileManager defaultManager] enumeratorAtURL:folder includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles errorHandler:^BOOL(NSURL *u, NSError *e) { return YES; }];
    for (NSURL *u in it) {
        if (![[u.pathExtension lowercaseString] isEqualToString:@"big"]) continue;
        NSFileHandle *f = [NSFileHandle fileHandleForReadingFromURL:u error:nil];
        NSData *d = [f readDataOfLength:4]; [f closeFile];
        if (d.length == 4 && memcmp(d.bytes, "BIGF", 4) == 0) return YES;
    }
    return NO;
}
static NSURL *RestoreFolder(NSString *key) {
    NSData *b = [[NSUserDefaults standardUserDefaults] dataForKey:key]; if (!b) return nil;
    BOOL stale = NO; NSURL *u = [NSURL URLByResolvingBookmarkData:b options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:nil];
    if (!u || ![u startAccessingSecurityScopedResource]) return nil;
    if (stale) { NSData *fresh = [u bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:nil]; if (fresh) [[NSUserDefaults standardUserDefaults] setObject:fresh forKey:key]; }
    [g_accessURLs addObject:u]; return u;
}
static void SaveBookmark(NSURL *u, NSString *key) {
    NSData *b = [u bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
    if (b) [[NSUserDefaults standardUserDefaults] setObject:b forKey:key];
}
static void ReleaseFolder(NSURL *u) { if (u) { [u stopAccessingSecurityScopedResource]; [g_accessURLs removeObject:u]; } }
static UIViewController *TopVC(UIViewController *v) { while (v.presentedViewController) v = v.presentedViewController; return v; }

@interface GeneralsLauncherController : UIViewController
@property(nonatomic,strong) NSURL *baseFolder;
@property(nonatomic,strong) NSURL *zhFolder;
@property(nonatomic,strong) UILabel *baseLabel;
@property(nonatomic,strong) UILabel *zhLabel;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UILabel *pickerDiagnostic;
@property(nonatomic,strong) UIButton *start;
@property(nonatomic,copy) void (^finish)(BOOL);
- (void)refresh;
@end

@implementation GeneralsLauncherController
- (UIColor *)olive { return [UIColor colorWithRed:.20 green:.25 blue:.17 alpha:1]; }
- (UIColor *)gold { return [UIColor colorWithRed:.83 green:.66 blue:.31 alpha:1]; }
- (UILabel *)label:(NSString *)s size:(CGFloat)n color:(UIColor *)c {
    UILabel *l=[UILabel new]; l.text=s; l.font=[UIFont systemFontOfSize:n weight:UIFontWeightSemibold]; l.textColor=c;
    l.numberOfLines=2; l.adjustsFontSizeToFitWidth=YES; l.minimumScaleFactor=.7; return l;
}
- (UIButton *)button:(NSString *)s action:(SEL)a {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem]; b.backgroundColor=self.olive; b.layer.cornerRadius=12;
    b.layer.borderWidth=1; b.layer.borderColor=self.gold.CGColor; b.contentEdgeInsets=UIEdgeInsetsMake(12,14,12,14);
    b.titleLabel.font=[UIFont systemFontOfSize:16 weight:UIFontWeightBold]; [b setTitle:s forState:UIControlStateNormal];
    [b setTitleColor:self.gold forState:UIControlStateNormal]; [b addTarget:self action:a forControlEvents:UIControlEventTouchUpInside]; return b;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.view.backgroundColor=[UIColor colorWithRed:.055 green:.067 blue:.055 alpha:1];
    UIStackView *root=[UIStackView new]; root.axis=UILayoutConstraintAxisVertical; root.alignment=UIStackViewAlignmentFill; root.spacing=5; root.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:root];
    UIView *top=[UIView new]; [root addArrangedSubview:top]; [top.heightAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.heightAnchor multiplier:.03].active=YES;
    UIView *header=[UIView new]; [root addArrangedSubview:header];
    [header.heightAnchor constraintEqualToConstant:62].active=YES;
    UILabel *head=[self label:@"GENERALS X  /  GAME DATA" size:13 color:self.gold];
    head.textAlignment=NSTextAlignmentCenter; head.translatesAutoresizingMaskIntoConstraints=NO;
    [header addSubview:head];
    UIImageView *logo=[UIImageView new];
    NSString *logoPath=[[NSBundle mainBundle] pathForResource:@"generalsx-launcher-logo" ofType:@"png"];
    logo.image=logoPath ? [UIImage imageWithContentsOfFile:logoPath] : nil;
    logo.contentMode=UIViewContentModeScaleAspectFit;
    logo.clipsToBounds=YES; logo.accessibilityLabel=@"Generals Zero Hour logo";
    logo.translatesAutoresizingMaskIntoConstraints=NO; logo.hidden=(logo.image==nil);
    [header addSubview:logo];
    [NSLayoutConstraint activateConstraints:@[
        [head.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [head.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [head.leadingAnchor constraintGreaterThanOrEqualToAnchor:header.leadingAnchor constant:54],
        [head.trailingAnchor constraintLessThanOrEqualToAnchor:header.trailingAnchor constant:-54],
        [logo.trailingAnchor constraintEqualToAnchor:header.trailingAnchor],
        [logo.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],
        [logo.widthAnchor constraintEqualToConstant:56],
        [logo.heightAnchor constraintEqualToConstant:56]
    ]];
    UIView *cardTopGap=[UIView new]; [root addArrangedSubview:cardTopGap]; [cardTopGap.heightAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.heightAnchor multiplier:.08].active=YES;
    UIStackView *cards=[UIStackView new]; cards.axis=UILayoutConstraintAxisHorizontal; cards.distribution=UIStackViewDistributionFillEqually; cards.spacing=14; [root addArrangedSubview:cards];
    [cards addArrangedSubview:[self button:@"OPEN BASE GAME" action:@selector(openBase)]];
    [cards addArrangedSubview:[self button:@"OPEN FILE GAME (ZH)" action:@selector(openZH)]];
    UIStackView *paths=[UIStackView new]; paths.axis=UILayoutConstraintAxisHorizontal; paths.distribution=UIStackViewDistributionFillEqually; paths.spacing=14; [root addArrangedSubview:paths];
    self.baseLabel=[self label:@"Base Generals: belum dipilih" size:11 color:UIColor.lightGrayColor];
    self.zhLabel=[self label:@"Zero Hour: belum dipilih" size:11 color:UIColor.lightGrayColor]; [paths addArrangedSubview:self.baseLabel]; [paths addArrangedSubview:self.zhLabel];
    UILabel *saveHead=[self label:@"PATH DIREKTORI SAVE GAME" size:11 color:self.gold]; saveHead.textAlignment=NSTextAlignmentCenter; [root addArrangedSubview:saveHead];
    UILabel *savePath=[self label:SaveDirectory() size:10 color:[UIColor colorWithWhite:.78 alpha:1]]; savePath.textAlignment=NSTextAlignmentCenter; [root addArrangedSubview:savePath];
    self.status=[self label:@"" size:12 color:[UIColor colorWithRed:1 green:.61 blue:.18 alpha:1]]; self.status.textAlignment=NSTextAlignmentCenter; [root addArrangedSubview:self.status];
    self.pickerDiagnostic=[self label:@"DIAGNOSTIK PICKER: belum dijalankan." size:10 color:[UIColor colorWithWhite:.72 alpha:1]];
    self.pickerDiagnostic.textAlignment=NSTextAlignmentCenter;
    [root addArrangedSubview:self.pickerDiagnostic];
    UIView *gap=[UIView new]; [root addArrangedSubview:gap]; [gap.heightAnchor constraintGreaterThanOrEqualToConstant:8].active=YES;
    self.start=[self button:@"START GAME" action:@selector(startGame)]; self.start.backgroundColor=[UIColor colorWithRed:.34 green:.39 blue:.20 alpha:1]; [root addArrangedSubview:self.start]; [self.start.heightAnchor constraintGreaterThanOrEqualToConstant:48].active=YES;
    UILabel *mark=[self label:@"Original Port by ammaarreshi" size:9 color:[UIColor colorWithWhite:.55 alpha:1]]; mark.textAlignment=NSTextAlignmentCenter; [root addArrangedSubview:mark];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[[root.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:22],[root.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-22],[root.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],[root.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],[cards.heightAnchor constraintGreaterThanOrEqualToConstant:64],[paths.heightAnchor constraintGreaterThanOrEqualToConstant:30]]];
    self.baseFolder=RestoreFolder(kBaseKey); self.zhFolder=RestoreFolder(kZHKey); [self refresh];
}
- (void)pick:(NSString *)key {
    UIDocumentPickerViewController *p=[[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder] asCopy:NO];
    p.delegate=g_pickerDelegate;
    GeneralsFolderPickerDelegate *delegate=(GeneralsFolderPickerDelegate *)g_pickerDelegate;
    delegate.diagnostic=^(NSString *message) {
        self.pickerDiagnostic.text=message;
    };
    delegate.completion=^(NSURL *u) {
        if (u) {
            if (![u startAccessingSecurityScopedResource]) {
                self.status.text=@"WARNING: iOS tidak memberikan akses folder.";
                self.pickerDiagnostic.text=@"DIAGNOSTIK: callback masuk, tetapi akses folder ditolak.";
            }
            else {
                if ([key isEqualToString:kBaseKey]) { ReleaseFolder(self.baseFolder); self.baseFolder=u; }
                else { ReleaseFolder(self.zhFolder); self.zhFolder=u; }
                [g_accessURLs addObject:u]; SaveBookmark(u,key); [self refresh];
                self.pickerDiagnostic.text=@"DIAGNOSTIK: folder diterima dan bookmark disimpan.";
            }
        } else if (!self.pickerDiagnostic.text.length ||
                   [self.pickerDiagnostic.text isEqualToString:@"DIAGNOSTIK: belum dijalankan."]) {
            self.pickerDiagnostic.text=@"DIAGNOSTIK: picker dibatalkan tanpa URL folder.";
        }
        // The delegate explicitly dismisses only the picker before this callback runs.
    };
    self.pickerDiagnostic.text=@"DIAGNOSTIK: picker dibuka — menunggu callback iOS...";
    [self presentViewController:p animated:YES completion:nil];
}
- (void)openBase { [self pick:kBaseKey]; }
- (void)openZH { [self pick:kZHKey]; }
- (void)refresh {
    self.baseLabel.text=self.baseFolder ? [@"Base Generals: " stringByAppendingString:self.baseFolder.lastPathComponent] : @"Base Generals: belum dipilih";
    self.zhLabel.text=self.zhFolder ? [@"Zero Hour: " stringByAppendingString:self.zhFolder.lastPathComponent] : @"Zero Hour: belum dipilih";
    BOOL b=self.baseFolder && HasBIG(self.baseFolder), z=self.zhFolder && HasBIG(self.zhFolder);
    self.start.enabled=(self.baseFolder != nil && self.zhFolder != nil); self.start.alpha=self.start.enabled?1:.48;
    if (!self.baseFolder && !self.zhFolder) self.status.text=@"Pilih folder Base Generals dan Zero Hour.";
    else if (self.baseFolder && !self.zhFolder) self.status.text=@"WARNING: Zero Hour files missing!";
    else if (!self.baseFolder && self.zhFolder) self.status.text=@"WARNING: Base Generals files missing!";
    else if (!b) self.status.text=@"WARNING: Base Generals BIG archive tidak ditemukan / tidak valid.";
    else if (!z) self.status.text=@"WARNING: Zero Hour BIG archive tidak ditemukan / tidak valid.";
    else self.status.text=@"DATA READY — kedua folder memiliki BIG archive.";
}
- (void)startGame {
    if (!self.start.enabled) return;

    BOOL baseOK = HasBIG(self.baseFolder);
    BOOL zhOK = HasBIG(self.zhFolder);
    if (!baseOK || !zhOK) {
        if (!baseOK && !zhOK) self.status.text=@"GAME DATA NOT FOUND — CHECK BOTH SELECTED FOLDERS.";
        else if (!baseOK) self.status.text=@"BASE GENERALS DATA NOT FOUND — CHECK BASE FOLDER.";
        else self.status.text=@"ZERO HOUR DATA NOT FOUND — CHECK ZH FOLDER.";
        self.status.textColor=[UIColor colorWithRed:1 green:.61 blue:.18 alpha:1];
        return;
    }

    setenv("CNC_GENERALS_PATH",self.baseFolder.fileSystemRepresentation,1);
    setenv("CNC_GENERALS_ZH_PATH",self.zhFolder.fileSystemRepresentation,1);
    if (self.finish) self.finish(YES);
}
@end

extern "C" bool GeneralsIOSRunLauncher(SDL_Window *sdlWindow) {
    @autoreleasepool {
        if (![NSThread isMainThread]) return false;
        g_accessURLs=[NSMutableArray array]; g_pickerDelegate=[GeneralsFolderPickerDelegate new];
        SDL_PropertiesID props=SDL_GetWindowProperties(sdlWindow);
        UIWindow *window=(__bridge UIWindow *)SDL_GetPointerProperty(props,SDL_PROP_WINDOW_UIKIT_WINDOW_POINTER,nullptr);
        if (!window || !window.rootViewController) return false;
        [window makeKeyAndVisible];
        GeneralsLauncherController *launcher=[GeneralsLauncherController new];
        __block BOOL done=NO, start=NO;
        __weak GeneralsLauncherController *weakLauncher = launcher;
        launcher.finish=^(BOOL value) {
            start=value; done=YES;
            [weakLauncher dismissViewControllerAnimated:NO completion:^{ CFRunLoopStop(CFRunLoopGetMain()); }];
        };
        [TopVC(window.rootViewController) presentViewController:launcher animated:NO completion:nil];
        while (!done) CFRunLoopRunInMode(kCFRunLoopDefaultMode,.25,true);
        return start;
    }
}
