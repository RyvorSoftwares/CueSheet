#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>

static NSString * const StoreKey = @"CueSheet.Library.v1";
static UIColor *Ink(void) { return [UIColor colorWithRed:0.12 green:0.15 blue:0.19 alpha:1]; }
static UIColor *Accent(void) { return [UIColor colorWithRed:0.14 green:0.48 blue:0.53 alpha:1]; }
static NSString *Clean(NSString *s) { return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @""; }
static NSMutableDictionary *NewSheet(NSString *name) { return [@{@"name":name,@"cues":[NSMutableArray array],@"position":@0} mutableCopy]; }

@interface CSStore : NSObject
@property(nonatomic,strong) NSMutableArray *sheets;
+ (instancetype)shared;
- (void)save;
@end
@implementation CSStore
+ (instancetype)shared {
    static CSStore *store; static dispatch_once_t once;
    dispatch_once(&once, ^{
        store=[CSStore new]; store.sheets=[NSMutableArray array];
        NSArray *saved=[[NSUserDefaults standardUserDefaults] arrayForKey:StoreKey];
        for (NSDictionary *item in saved) {
            if (![item isKindOfClass:[NSDictionary class]] || ![item[@"name"] isKindOfClass:[NSString class]] || ![item[@"cues"] isKindOfClass:[NSArray class]]) continue;
            NSMutableDictionary *sheet=[NewSheet(item[@"name"]) mutableCopy];
            for (NSDictionary *cue in item[@"cues"]) {
                if ([cue isKindOfClass:[NSDictionary class]] && [cue[@"title"] isKindOfClass:[NSString class]]) {
                    [sheet[@"cues"] addObject:[@{@"title":cue[@"title"],@"trigger":[cue[@"trigger"] isKindOfClass:[NSString class]]?cue[@"trigger"]:@"",@"notes":[cue[@"notes"] isKindOfClass:[NSString class]]?cue[@"notes"]:@""} mutableCopy]];
                }
            }
            NSInteger pos=[item[@"position"] respondsToSelector:@selector(integerValue)]?[item[@"position"] integerValue]:0;
            sheet[@"position"]=@(MAX(0,MIN(pos,(NSInteger)[sheet[@"cues"] count])));
            [store.sheets addObject:sheet];
        }
    }); return store;
}
- (void)save { NSUserDefaults *d=[NSUserDefaults standardUserDefaults]; [d setObject:self.sheets forKey:StoreKey]; [d synchronize]; }
@end

static void AskName(UIViewController *vc, NSString *heading, NSString *current, void (^done)(NSString *)) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:heading message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Show / cue sheet name"; f.text=current; f.autocapitalizationType=UITextAutocapitalizationTypeSentences;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    UIAlertAction *save=[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){NSString *name=Clean(a.textFields.firstObject.text); if(name.length)done(name);}];
    [a addAction:save]; [vc presentViewController:a animated:YES completion:nil];
}
static void Confirm(UIViewController *vc, NSString *heading, NSString *message, void (^done)(void)) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:heading message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Confirm" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){done();}]];
    [vc presentViewController:a animated:YES completion:nil];
}

@interface CSEditor : UIViewController <UITextFieldDelegate>
@property(nonatomic,strong) NSDictionary *cue;
@property(nonatomic,copy) void (^completion)(NSDictionary *);
@property(nonatomic,strong) UITextField *actionField;
@property(nonatomic,strong) UITextField *triggerField;
@property(nonatomic,strong) UITextView *notesField;
@property(nonatomic,strong) UIScrollView *scroll;
@end
@implementation CSEditor
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=self.cue?@"Edit cue":@"New cue"; self.view.backgroundColor=[UIColor groupTableViewBackgroundColor];
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    self.scroll=[[UIScrollView alloc] initWithFrame:self.view.bounds]; self.scroll.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight; self.scroll.alwaysBounceVertical=YES; self.scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag; [self.view addSubview:self.scroll];
    NSArray *labels=@[@"ACTION / DESCRIPTION",@"TRIGGER / STANDBY (OPTIONAL)",@"NOTES (OPTIONAL)"];
    for (NSUInteger i=0;i<labels.count;i++) { UILabel *l=[UILabel new]; l.tag=100+i;l.text=labels[i];l.font=[UIFont boldSystemFontOfSize:13];l.textColor=[UIColor darkGrayColor];[self.scroll addSubview:l]; }
    self.actionField=[UITextField new];self.triggerField=[UITextField new];
    for(UITextField *f in @[self.actionField,self.triggerField]){f.borderStyle=UITextBorderStyleRoundedRect;f.font=[UIFont systemFontOfSize:20];f.delegate=self;f.autocapitalizationType=UITextAutocapitalizationTypeSentences;[self.scroll addSubview:f];}
    self.actionField.placeholder=@"e.g. Fade house lights";self.actionField.text=self.cue[@"title"];self.actionField.returnKeyType=UIReturnKeyNext;
    self.triggerField.placeholder=@"e.g. When doors close";self.triggerField.text=self.cue[@"trigger"];self.triggerField.returnKeyType=UIReturnKeyNext;
    self.notesField=[UITextView new];self.notesField.font=[UIFont systemFontOfSize:20];self.notesField.text=self.cue[@"notes"]?:@"";self.notesField.layer.cornerRadius=6;[self.scroll addSubview:self.notesField];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; CGFloat w=MIN(self.scroll.bounds.size.width-40,720),x=(self.scroll.bounds.size.width-w)/2; CGFloat y=20; for(NSUInteger i=0;i<3;i++){[self.scroll viewWithTag:100+i].frame=CGRectMake(x,y,w,22);y+=28;UIView *f=i==0?(UIView *)self.actionField:i==1?(UIView *)self.triggerField:(UIView *)self.notesField;CGFloat h=i==2?200:48;f.frame=CGRectMake(x,y,w,h);y+=h+22;}self.scroll.contentSize=CGSizeMake(self.scroll.bounds.size.width,y);}
- (void)keyboard:(NSNotification *)n { CGRect r=[self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil]; CGFloat overlap=MAX(0,CGRectGetMaxY(self.view.bounds)-CGRectGetMinY(r)); UIEdgeInsets inset=self.scroll.contentInset;inset.bottom=overlap;self.scroll.contentInset=inset;self.scroll.scrollIndicatorInsets=inset; if(self.notesField.isFirstResponder)[self.scroll scrollRectToVisible:self.notesField.frame animated:YES];}
- (BOOL)textFieldShouldReturn:(UITextField *)f { if(f==self.actionField)[self.triggerField becomeFirstResponder];else [self.notesField becomeFirstResponder];return NO;}
- (void)cancel { [self dismissViewControllerAnimated:YES completion:nil]; }
- (void)save { NSString *title=Clean(self.actionField.text);if(!title.length){[self.actionField becomeFirstResponder];return;} if(self.completion)self.completion(@{@"title":title,@"trigger":Clean(self.triggerField.text),@"notes":Clean(self.notesField.text)});[self dismissViewControllerAnimated:YES completion:nil];}
@end

@interface CSShow : UIViewController
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,strong) UILabel *counter;
@property(nonatomic,strong) UITextView *body;
@property(nonatomic,strong) UIButton *previous;
@property(nonatomic,strong) UIButton *next;
@property(nonatomic,assign) BOOL oldIdle;
@end
@implementation CSShow
- (void)viewDidLoad {
    [super viewDidLoad];self.title=self.sheet[@"name"];self.view.backgroundColor=[UIColor colorWithWhite:0.07 alpha:1];
    self.counter=[UILabel new];self.counter.textColor=[UIColor colorWithRed:0.49 green:0.85 blue:0.80 alpha:1];self.counter.font=[UIFont boldSystemFontOfSize:24];self.counter.textAlignment=NSTextAlignmentCenter;[self.view addSubview:self.counter];
    self.body=[UITextView new];self.body.backgroundColor=[UIColor clearColor];self.body.editable=NO;self.body.selectable=NO;self.body.textContainerInset=UIEdgeInsetsMake(16,10,16,10);[self.view addSubview:self.body];
    self.previous=[self button:@"Previous" action:@selector(back) color:[UIColor colorWithWhite:0.22 alpha:1]];
    self.next=[self button:@"GO / Next" action:@selector(advance) color:Accent()];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Restart" style:UIBarButtonItemStylePlain target:self action:@selector(restart)];
    [self render];
}
- (UIButton *)button:(NSString *)title action:(SEL)action color:(UIColor *)color { UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];[b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];[b setTitleColor:[UIColor grayColor] forState:UIControlStateDisabled];b.titleLabel.font=[UIFont boldSystemFontOfSize:23];b.backgroundColor=color;b.layer.cornerRadius=10;[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];return b;}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated];self.oldIdle=[UIApplication sharedApplication].idleTimerDisabled;[UIApplication sharedApplication].idleTimerDisabled=YES;self.navigationController.navigationBar.barStyle=UIBarStyleBlack;self.navigationController.navigationBar.tintColor=[UIColor whiteColor];}
- (void)viewWillDisappear:(BOOL)animated { [super viewWillDisappear:animated];[UIApplication sharedApplication].idleTimerDisabled=self.oldIdle;self.navigationController.navigationBar.barStyle=UIBarStyleDefault;self.navigationController.navigationBar.tintColor=Accent();}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height,top=self.topLayoutGuide.length,bottom=self.bottomLayoutGuide.length;CGFloat pad=24,bh=76;self.counter.frame=CGRectMake(pad,top+12,w-2*pad,42);self.body.frame=CGRectMake(pad,top+60,w-2*pad,MAX(1,h-top-bottom-60-bh-44));CGFloat bw=(w-3*pad)/2;self.previous.frame=CGRectMake(pad,h-bottom-bh-pad,bw,bh);self.next.frame=CGRectMake(2*pad+bw,h-bottom-bh-pad,bw,bh);}
- (void)render {
    NSArray *cues=self.sheet[@"cues"];NSInteger n=cues.count,p=MAX(0,MIN([self.sheet[@"position"] integerValue],n));self.sheet[@"position"]=@(p);
    NSMutableAttributedString *text=[NSMutableAttributedString new];
    void (^line)(NSString *,CGFloat,UIColor *,BOOL)=^(NSString *s,CGFloat size,UIColor *color,BOOL bold){[text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size],NSForegroundColorAttributeName:color}]];};
    if(p>=n){self.counter.text=n?@"SHOW COMPLETE":@"NO CUES";line(n?@"All cues completed.\n":@"Add cues to this sheet first.\n",34,[UIColor whiteColor],YES);}
    else {
        NSDictionary *c=cues[p];self.counter.text=[NSString stringWithFormat:@"CUE %ld OF %ld",(long)p+1,(long)n];
        line([c[@"title"] stringByAppendingString:@"\n\n"],36,[UIColor whiteColor],YES);
        if([c[@"trigger"] length]){line(@"TRIGGER / STANDBY\n",15,[UIColor lightGrayColor],YES);line([c[@"trigger"] stringByAppendingString:@"\n\n"],25,[UIColor whiteColor],NO);}
        if([c[@"notes"] length]){line(@"NOTES\n",15,[UIColor lightGrayColor],YES);line([c[@"notes"] stringByAppendingString:@"\n\n"],23,[UIColor whiteColor],NO);}
        if(p+1<n){line(@"UP NEXT\n",15,[UIColor lightGrayColor],YES);line([NSString stringWithFormat:@"Cue %ld · %@",(long)p+2,cues[p+1][@"title"]],23,[UIColor lightGrayColor],NO);}
    }
    self.body.attributedText=text;[self.body setContentOffset:CGPointZero animated:NO];self.previous.enabled=p>0;self.next.enabled=p<n;self.previous.alpha=p>0?1:0.5;self.next.alpha=p<n?1:0.5;[[CSStore shared] save];
}
- (void)back {self.sheet[@"position"]=@(MAX(0,[self.sheet[@"position"] integerValue]-1));[self render];}
- (void)advance {self.sheet[@"position"]=@(MIN((NSInteger)[self.sheet[@"cues"] count],[self.sheet[@"position"] integerValue]+1));[self render];}
- (void)restart {Confirm(self,@"Restart show?",@"This returns to Cue 1.",^{self.sheet[@"position"]=@0;[self render];});}
@end

@interface CSCues : UITableViewController
@property(nonatomic,strong) NSMutableDictionary *sheet;
@end
@implementation CSCues
- (NSMutableArray *)cues {return self.sheet[@"cues"];}
- (void)viewDidLoad { [super viewDidLoad];self.title=self.sheet[@"name"];self.tableView.rowHeight=UITableViewAutomaticDimension;self.tableView.estimatedRowHeight=74;
    self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addCue)],self.editButtonItem];
    self.toolbarItems=@[[[UIBarButtonItem alloc] initWithTitle:@"Rename sheet" style:UIBarButtonItemStylePlain target:self action:@selector(rename)],[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],[[UIBarButtonItem alloc] initWithTitle:@"Show mode" style:UIBarButtonItemStyleDone target:self action:@selector(show)]];
}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:NO animated:animated];[self refresh];}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];[self.navigationController setToolbarHidden:YES animated:animated];}
- (void)refresh { [self.tableView reloadData];((UIBarButtonItem *)self.toolbarItems.lastObject).enabled=self.cues.count>0;UILabel *empty=[UILabel new];empty.text=@"No cues yet. Tap + to add Cue 1.";empty.textAlignment=NSTextAlignmentCenter;empty.textColor=[UIColor grayColor];empty.numberOfLines=0;self.tableView.backgroundView=self.cues.count?nil:empty;}
- (void)rename {AskName(self,@"Rename cue sheet",self.sheet[@"name"],^(NSString *name){self.sheet[@"name"]=name;self.title=name;[[CSStore shared] save];});}
- (void)show {if(!self.cues.count)return;[self setEditing:NO animated:NO];CSShow *vc=[CSShow new];vc.sheet=self.sheet;[self.navigationController pushViewController:vc animated:YES];}
- (void)addCue {[self editCueAt:NSNotFound];}
- (void)editCueAt:(NSUInteger)index {
    CSEditor *vc=[CSEditor new];if(index!=NSNotFound)vc.cue=self.cues[index];__weak CSCues *weakSelf=self;
    vc.completion=^(NSDictionary *cue){CSCues *s=weakSelf;if(!s)return;if(index==NSNotFound)[s.cues addObject:[cue mutableCopy]];else if(index<s.cues.count)s.cues[index]=[cue mutableCopy];[[CSStore shared] save];[s refresh];};
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:vc];nav.modalPresentationStyle=UIModalPresentationFormSheet;nav.navigationBar.tintColor=Accent();[self presentViewController:nav animated:YES completion:nil];
}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.cues.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *c=[t dequeueReusableCellWithIdentifier:@"cue"];if(!c)c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cue"];NSDictionary *cue=self.cues[path.row];c.textLabel.text=[NSString stringWithFormat:@"Cue %ld   %@",(long)path.row+1,cue[@"title"]];c.textLabel.font=[UIFont boldSystemFontOfSize:20];c.textLabel.numberOfLines=0;c.textLabel.textColor=Ink();c.detailTextLabel.text=[cue[@"trigger"] length]?cue[@"trigger"]:cue[@"notes"];c.detailTextLabel.font=[UIFont systemFontOfSize:16];c.detailTextLabel.numberOfLines=0;c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {[t deselectRowAtIndexPath:p animated:YES];[self editCueAt:p.row];}
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)p{return YES;}
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to{ id cue=self.cues[from.row];[self.cues removeObjectAtIndex:from.row];[self.cues insertObject:cue atIndex:to.row];self.sheet[@"position"]=@0;[[CSStore shared] save];[t reloadData];}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p{if(style==UITableViewCellEditingStyleDelete)Confirm(self,@"Delete cue?",@"Remaining cues will be renumbered and show progress reset.",^{[self.cues removeObjectAtIndex:p.row];self.sheet[@"position"]=@0;[[CSStore shared] save];[self refresh];});}
@end

@interface CSLibrary : UITableViewController
@end
@implementation CSLibrary
- (void)viewDidLoad{[super viewDidLoad];self.title=@"CueSheet";self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addSheet)];self.navigationItem.leftBarButtonItem=self.editButtonItem;self.tableView.rowHeight=78;}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:YES animated:animated];[self refresh];}
- (void)refresh{[self.tableView reloadData];UILabel *l=[UILabel new];l.text=@"Your cue sheets will appear here.\nTap + to create a show.";l.numberOfLines=0;l.textAlignment=NSTextAlignmentCenter;l.textColor=[UIColor grayColor];self.tableView.backgroundView=[CSStore shared].sheets.count?nil:l;}
- (void)addSheet{AskName(self,@"New cue sheet",nil,^(NSString *name){NSMutableDictionary *s=NewSheet(name);[[CSStore shared].sheets addObject:s];[[CSStore shared] save];[self refresh];[self open:s];});}
- (void)open:(NSMutableDictionary *)s{CSCues *vc=[[CSCues alloc] initWithStyle:UITableViewStylePlain];vc.sheet=s;[self.navigationController pushViewController:vc animated:YES];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return [CSStore shared].sheets.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{UITableViewCell *c=[t dequeueReusableCellWithIdentifier:@"sheet"];if(!c)c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"sheet"];NSDictionary *s=[CSStore shared].sheets[p.row];c.textLabel.text=s[@"name"];c.textLabel.font=[UIFont boldSystemFontOfSize:22];c.detailTextLabel.text=[NSString stringWithFormat:@"%lu cues",(unsigned long)[s[@"cues"] count]];c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{[t deselectRowAtIndexPath:p animated:YES];[self open:[CSStore shared].sheets[p.row]];}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p{if(style==UITableViewCellEditingStyleDelete)Confirm(self,@"Delete cue sheet?",@"This permanently removes all cues in the sheet.",^{[[CSStore shared].sheets removeObjectAtIndex:p.row];[[CSStore shared] save];[self refresh];});}
@end

@interface CSApp : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation CSApp
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options{self.window=[[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];CSLibrary *lib=[[CSLibrary alloc] initWithStyle:UITableViewStylePlain];UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:lib];nav.navigationBar.tintColor=Accent();nav.toolbar.tintColor=Accent();self.window.rootViewController=nav;[self.window makeKeyAndVisible];return YES;}
- (void)applicationDidEnterBackground:(UIApplication *)app{[[CSStore shared] save];}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass([CSApp class]));}}
