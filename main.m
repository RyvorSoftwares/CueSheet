#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>

static NSString * const StoreKey = @"CueSheet.Library.v1";
static UIColor *Ink(void) { return [UIColor colorWithRed:0.12 green:0.15 blue:0.19 alpha:1]; }
static UIColor *Accent(void) { return [UIColor colorWithRed:0.14 green:0.48 blue:0.53 alpha:1]; }
static NSString *Clean(NSString *s) { return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @""; }
static NSString * const BackupKey = @"CueSheet.Library.before1.1";
static NSInteger Num(id value, NSInteger fallback) { NSInteger n=[value respondsToSelector:@selector(integerValue)]?[value integerValue]:fallback;return n>0?MIN(n,999):fallback; }
static NSInteger Spot(id value) { return Num(value,2)==1?1:2; }
static NSString *Str(id value) { return [value isKindOfClass:[NSString class]]?value:@""; }
static NSInteger Act(NSDictionary *c) {return Num(c[@"act"],1);}
static NSInteger Scene(NSDictionary *c) {return Num(c[@"scene"],1);}
static NSString *SectionName(NSDictionary *c) {return [NSString stringWithFormat:@"Act %ld · Scene %ld",(long)Act(c),(long)Scene(c)];}
static BOOL SameSection(NSDictionary *a,NSDictionary *b) {return Act(a)==Act(b)&&Scene(a)==Scene(b);}
static NSString *SpotTitle(NSDictionary *c,NSInteger spot) {return Spot(c[@"spot"])==spot?Str(c[@"title"]):Str(c[@"otherTitle"]);}
static NSString *SpotNotes(NSDictionary *c,NSInteger spot) {return Spot(c[@"spot"])==spot?Str(c[@"notes"]):Str(c[@"otherNotes"]);}
static NSInteger CompareSection(NSDictionary *a,NSDictionary *b) {if(Act(a)!=Act(b))return Act(a)<Act(b)?-1:1;if(Scene(a)!=Scene(b))return Scene(a)<Scene(b)?-1:1;return 0;}
static void SortCues(NSMutableArray *cues) { [cues sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a,id b){return (NSComparisonResult)CompareSection(a,b);}]; }
static NSMutableDictionary *NewSheet(NSString *name) { return [@{@"name":name,@"cues":[NSMutableArray array],@"position":@0,@"mySpot":@2,@"showOther":@YES,@"schema":@2} mutableCopy]; }
static NSMutableDictionary *NormalizeCue(NSDictionary *cue, NSInteger defaultSpot) {
    return [@{@"title":Str(cue[@"title"]),@"trigger":Str(cue[@"trigger"]),@"notes":Str(cue[@"notes"]),@"act":@(Act(cue)),@"scene":@(Scene(cue)),@"spot":@(cue[@"spot"]?Spot(cue[@"spot"]):defaultSpot),@"otherTitle":Str(cue[@"otherTitle"]),@"otherNotes":Str(cue[@"otherNotes"])} mutableCopy];
}

@interface CSStore : NSObject
@property(nonatomic,strong) NSMutableArray *sheets;
+ (instancetype)shared;
- (void)save;
@end
static CSStore *store;
static dispatch_once_t once;
@implementation CSStore
+ (instancetype)shared {
    dispatch_once(&once, ^{
        store=[CSStore new]; store.sheets=[NSMutableArray array];
        NSUserDefaults *defaults=[NSUserDefaults standardUserDefaults];
        NSArray *saved=[defaults arrayForKey:StoreKey];
        BOOL legacy=NO;
        for(id item in saved)if([item isKindOfClass:[NSDictionary class]] && !item[@"schema"]){legacy=YES;break;}
        if(legacy && ![defaults objectForKey:BackupKey]){[defaults setObject:saved forKey:BackupKey];[defaults synchronize];}
        for (NSDictionary *item in saved) {
            if (![item isKindOfClass:[NSDictionary class]] || ![item[@"name"] isKindOfClass:[NSString class]] || ![item[@"cues"] isKindOfClass:[NSArray class]]) continue;
            NSMutableDictionary *sheet=NewSheet(item[@"name"]);
            NSInteger legacySpot=[item[@"name"] rangeOfString:@"spot 1" options:NSCaseInsensitiveSearch].location!=NSNotFound?1:2;
            sheet[@"mySpot"]=@(item[@"mySpot"]?Spot(item[@"mySpot"]):legacySpot);
            sheet[@"showOther"]=item[@"showOther"]?@([item[@"showOther"] boolValue]):@YES;
            for (NSDictionary *cue in item[@"cues"]) {
                if ([cue isKindOfClass:[NSDictionary class]] && [cue[@"title"] isKindOfClass:[NSString class]]) {
                    [sheet[@"cues"] addObject:NormalizeCue(cue,legacySpot)];
                }
            }
            NSInteger pos=[item[@"position"] respondsToSelector:@selector(integerValue)]?[item[@"position"] integerValue]:0;
            sheet[@"position"]=@(MAX(0,MIN(pos,(NSInteger)[sheet[@"cues"] count])));
            [store.sheets addObject:sheet];
        }
        if(legacy)[store save];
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
@property(nonatomic,strong) NSDictionary *defaults;
@property(nonatomic,copy) void (^completion)(NSDictionary *,BOOL);
@property(nonatomic,strong) UITextField *actField;
@property(nonatomic,strong) UITextField *sceneField;
@property(nonatomic,strong) UITextField *actionField;
@property(nonatomic,strong) UITextField *triggerField;
@property(nonatomic,strong) UITextView *notesField;
@property(nonatomic,strong) UITextField *otherField;
@property(nonatomic,strong) UITextView *otherNotes;
@property(nonatomic,strong) UISegmentedControl *spotControl;
@property(nonatomic,strong) UISwitch *following;
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) NSMutableArray *fields;
@property(nonatomic,strong) NSMutableArray *labels;
@end
@implementation CSEditor
- (UITextField *)field:(NSString *)placeholder value:(NSString *)value numeric:(BOOL)numeric {
    UITextField *f=[UITextField new];f.borderStyle=UITextBorderStyleRoundedRect;f.font=[UIFont systemFontOfSize:19];f.delegate=self;f.placeholder=placeholder;f.text=value;f.keyboardType=numeric?UIKeyboardTypeNumberPad:UIKeyboardTypeDefault;f.autocapitalizationType=UITextAutocapitalizationTypeSentences;[f addTarget:self action:@selector(focus:) forControlEvents:UIControlEventEditingDidBegin];return f;
}
- (UITextView *)notes:(NSString *)value {UITextView *v=[UITextView new];v.font=[UIFont systemFontOfSize:19];v.text=value;v.layer.cornerRadius=6;return v;}
- (void)addField:(UIView *)field label:(NSString *)label {UILabel *l=[UILabel new];l.text=label;l.font=[UIFont boldSystemFontOfSize:13];l.textColor=[UIColor darkGrayColor];l.numberOfLines=2;[self.scroll addSubview:l];[self.scroll addSubview:field];[self.labels addObject:l];[self.fields addObject:field];}
- (void)viewDidLoad {
    [super viewDidLoad];self.title=self.cue?@"Edit cue":@"New cue";self.view.backgroundColor=[UIColor groupTableViewBackgroundColor];
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    self.scroll=[[UIScrollView alloc] initWithFrame:self.view.bounds];self.scroll.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.scroll.alwaysBounceVertical=YES;self.scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;[self.view addSubview:self.scroll];self.fields=[NSMutableArray array];self.labels=[NSMutableArray array];
    NSDictionary *seed=self.cue?:self.defaults?:@{};
    self.actField=[self field:@"Act number" value:[NSString stringWithFormat:@"%ld",(long)Act(seed)] numeric:YES];[self addField:self.actField label:@"ACT"];
    self.sceneField=[self field:@"Scene number" value:[NSString stringWithFormat:@"%ld",(long)Scene(seed)] numeric:YES];[self addField:self.sceneField label:@"SCENE"];
    if(self.cue){self.following=[UISwitch new];[self addField:self.following label:@"MOVE THIS AND FOLLOWING CUES IN THE ORIGINAL SCENE"];}
    self.triggerField=[self field:@"e.g. On entrance" value:Str(self.cue[@"trigger"]) numeric:NO];[self addField:self.triggerField label:@"SHARED TRIGGER / STANDBY"];
    self.spotControl=[[UISegmentedControl alloc] initWithItems:@[@"Spot 1",@"Spot 2"]];self.spotControl.selectedSegmentIndex=Spot(seed[@"spot"])-1;[self.spotControl addTarget:self action:@selector(spotChanged) forControlEvents:UIControlEventValueChanged];[self addField:self.spotControl label:@"PRIMARY SPOT"];
    self.actionField=[self field:@"e.g. Pick up Comics" value:Str(self.cue[@"title"]) numeric:NO];[self addField:self.actionField label:@"PRIMARY ACTION"];
    self.notesField=[self notes:Str(self.cue[@"notes"])];[self addField:self.notesField label:@"PRIMARY NOTES (OPTIONAL)"];
    self.otherField=[self field:@"Leave blank if no new action" value:Str(self.cue[@"otherTitle"]) numeric:NO];[self addField:self.otherField label:@"OTHER SPOT ACTION (OPTIONAL)"];
    self.otherNotes=[self notes:Str(self.cue[@"otherNotes"])];[self addField:self.otherNotes label:@"OTHER SPOT NOTES (OPTIONAL)"];
    [self updateSpotLabels];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(textFocus:) name:UITextViewTextDidBeginEditingNotification object:nil];
}
- (void)dealloc {[[NSNotificationCenter defaultCenter] removeObserver:self];}
- (void)updateSpotLabels {NSInteger s=self.spotControl.selectedSegmentIndex+1;for(NSUInteger i=0;i<self.fields.count;i++){UIView *v=self.fields[i];UILabel *l=self.labels[i];if(v==self.actionField)l.text=[NSString stringWithFormat:@"SPOT %ld ACTION",(long)s];if(v==self.notesField)l.text=[NSString stringWithFormat:@"SPOT %ld NOTES (OPTIONAL)",(long)s];if(v==self.otherField)l.text=[NSString stringWithFormat:@"SPOT %ld ACTION (OPTIONAL)",(long)(3-s)];if(v==self.otherNotes)l.text=[NSString stringWithFormat:@"SPOT %ld NOTES (OPTIONAL)",(long)(3-s)];}}
- (void)spotChanged {[self updateSpotLabels];}
- (void)viewDidLayoutSubviews {[super viewDidLayoutSubviews];CGFloat w=MAX(100,MIN(self.scroll.bounds.size.width-36,720)),x=(self.scroll.bounds.size.width-w)/2,y=16;for(NSUInteger i=0;i<self.fields.count;i++){UILabel *l=self.labels[i];UIView *v=self.fields[i];CGFloat lh=v==self.following?38:22;l.frame=CGRectMake(x,y,w,lh);y+=lh+4;CGFloat h=[v isKindOfClass:[UITextView class]]?100:44;if(v==self.following){v.frame=CGRectMake(x,y,51,31);h=34;}else v.frame=CGRectMake(x,y,w,h);y+=h+15;}self.scroll.contentSize=CGSizeMake(self.scroll.bounds.size.width,y);}
- (void)focus:(UIView *)v {[self.scroll scrollRectToVisible:CGRectInset(v.frame,0,-12) animated:YES];}
- (void)textFocus:(NSNotification *)n {if([self.fields containsObject:n.object])[self focus:n.object];}
- (void)keyboard:(NSNotification *)n {CGRect r=[self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];CGFloat overlap=MAX(0,CGRectGetMaxY(self.view.bounds)-CGRectGetMinY(r));UIEdgeInsets inset=self.scroll.contentInset;inset.bottom=overlap;self.scroll.contentInset=inset;self.scroll.scrollIndicatorInsets=inset;for(UIView *v in self.fields)if(v.isFirstResponder)[self focus:v];}
- (BOOL)textFieldShouldReturn:(UITextField *)f {[f resignFirstResponder];return NO;}
- (void)cancel {[self dismissViewControllerAnimated:YES completion:nil];}
- (void)save {
    NSString *title=Clean(self.actionField.text),*other=Clean(self.otherField.text);NSInteger spot=self.spotControl.selectedSegmentIndex+1;NSString *notes=Clean(self.notesField.text),*otherNotes=Clean(self.otherNotes.text);
    NSInteger act=[self.actField.text integerValue],scene=[self.sceneField.text integerValue];
    NSCharacterSet *notDigits=[[NSCharacterSet decimalDigitCharacterSet] invertedSet];
    if(act<1||act>999||scene<1||scene>999||[self.actField.text rangeOfCharacterFromSet:notDigits].location!=NSNotFound||[self.sceneField.text rangeOfCharacterFromSet:notDigits].location!=NSNotFound){UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Enter valid act and scene numbers" message:@"Use whole numbers from 1 to 999." preferredStyle:UIAlertControllerStyleAlert];[a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];[self presentViewController:a animated:YES completion:nil];return;}
    if(!title.length && other.length){title=other;other=@"";NSString *tmp=notes;notes=otherNotes;otherNotes=tmp;spot=3-spot;}
    if(!title.length){[self.actionField becomeFirstResponder];return;}
    if(self.completion)self.completion(@{@"title":title,@"trigger":Clean(self.triggerField.text),@"notes":notes,@"act":@(act),@"scene":@(scene),@"spot":@(spot),@"otherTitle":other,@"otherNotes":otherNotes},self.following.isOn);
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface CSJump : UITableViewController
@property(nonatomic,strong) NSArray *cues;
@property(nonatomic,copy) void (^selected)(NSInteger);
@property(nonatomic,strong) NSMutableArray *starts;
@end
@implementation CSJump
- (void)viewDidLoad {[super viewDidLoad];self.title=@"Jump to scene";self.starts=[NSMutableArray array];for(NSUInteger i=0;i<self.cues.count;i++)if(i==0||!SameSection(self.cues[i],self.cues[i-1]))[self.starts addObject:@(i)];self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];self.tableView.rowHeight=60;}
- (void)close {[self dismissViewControllerAnimated:YES completion:nil];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.starts.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];NSInteger i=[self.starts[p.row] integerValue];cell.textLabel.text=SectionName(self.cues[i]);cell.detailTextLabel.text=[NSString stringWithFormat:@"Starts at Cue %ld · %@",(long)i+1,Str(self.cues[i][@"title"])];return cell;}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{NSInteger i=[self.starts[p.row] integerValue];void (^selected)(NSInteger)=self.selected;[self dismissViewControllerAnimated:YES completion:^{if(selected)selected(i);}];}
@end

@interface CSShow : UIViewController
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,strong) UILabel *counter;
@property(nonatomic,strong) UILabel *sectionLabel;
@property(nonatomic,strong) UISegmentedControl *spotControl;
@property(nonatomic,strong) UIButton *otherToggle;
@property(nonatomic,strong) UITextView *body;
@property(nonatomic,strong) UITextView *otherBody;
@property(nonatomic,strong) UITextView *triggerBody;
@property(nonatomic,strong) UIButton *previous;
@property(nonatomic,strong) UIButton *next;
@property(nonatomic,assign) BOOL oldIdle;
@end
@implementation CSShow
- (UITextView *)panel {UITextView *v=[UITextView new];v.backgroundColor=[UIColor colorWithWhite:0.13 alpha:1];v.layer.cornerRadius=8;v.editable=NO;v.selectable=NO;v.textContainerInset=UIEdgeInsetsMake(16,12,16,12);[self.view addSubview:v];return v;}
- (UILabel *)label:(CGFloat)size color:(UIColor *)color {UILabel *l=[UILabel new];l.textColor=color;l.font=[UIFont boldSystemFontOfSize:size];l.textAlignment=NSTextAlignmentCenter;l.adjustsFontSizeToFitWidth=YES;[self.view addSubview:l];return l;}
- (void)viewDidLoad {
    [super viewDidLoad];self.title=self.sheet[@"name"];self.view.backgroundColor=[UIColor colorWithWhite:0.07 alpha:1];
    self.sectionLabel=[self label:20 color:[UIColor lightGrayColor]];self.counter=[self label:26 color:[UIColor colorWithRed:0.49 green:0.85 blue:0.80 alpha:1]];
    self.spotControl=[[UISegmentedControl alloc] initWithItems:@[@"I'm Spot 1",@"I'm Spot 2"]];self.spotControl.tintColor=[UIColor colorWithRed:0.49 green:0.85 blue:0.80 alpha:1];self.spotControl.selectedSegmentIndex=Spot(self.sheet[@"mySpot"])-1;[self.spotControl addTarget:self action:@selector(changeSpot) forControlEvents:UIControlEventValueChanged];[self.view addSubview:self.spotControl];
    self.otherToggle=[self button:@"Other spot" action:@selector(toggleOther) color:[UIColor colorWithWhite:0.22 alpha:1]];self.otherToggle.titleLabel.font=[UIFont systemFontOfSize:15];
    self.triggerBody=[self panel];self.triggerBody.backgroundColor=[UIColor colorWithWhite:0.19 alpha:1];self.triggerBody.textContainerInset=UIEdgeInsetsMake(10,12,10,12);self.body=[self panel];self.otherBody=[self panel];self.previous=[self button:@"Previous" action:@selector(back) color:[UIColor colorWithWhite:0.22 alpha:1]];self.next=[self button:@"GO / Next" action:@selector(advance) color:Accent()];
    self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc] initWithTitle:@"Jump" style:UIBarButtonItemStylePlain target:self action:@selector(jump)],[[UIBarButtonItem alloc] initWithTitle:@"Restart" style:UIBarButtonItemStylePlain target:self action:@selector(restart)]];
    [self render];
}
- (UIButton *)button:(NSString *)title action:(SEL)action color:(UIColor *)color {UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];[b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];[b setTitleColor:[UIColor grayColor] forState:UIControlStateDisabled];b.titleLabel.font=[UIFont boldSystemFontOfSize:23];b.backgroundColor=color;b.layer.cornerRadius=8;[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];return b;}
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];self.oldIdle=[UIApplication sharedApplication].idleTimerDisabled;[UIApplication sharedApplication].idleTimerDisabled=YES;self.navigationController.navigationBar.barStyle=UIBarStyleBlack;self.navigationController.navigationBar.tintColor=[UIColor whiteColor];}
- (void)viewWillDisappear:(BOOL)animated {[super viewWillDisappear:animated];[UIApplication sharedApplication].idleTimerDisabled=self.oldIdle;self.navigationController.navigationBar.barStyle=UIBarStyleDefault;self.navigationController.navigationBar.tintColor=Accent();}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height,top=self.topLayoutGuide.length,bottom=self.bottomLayoutGuide.length,pad=16,bh=64;
    self.sectionLabel.frame=CGRectMake(pad,top+6,w-2*pad,27);self.counter.frame=CGRectMake(pad,top+34,w-2*pad,34);
    CGFloat cw=MIN(360,w-2*pad),toggleW=MIN(160,cw*.42),x=(w-cw)/2;
    self.spotControl.frame=CGRectMake(x,top+73,cw-toggleW-8,34);self.otherToggle.frame=CGRectMake(x+cw-toggleW,top+73,toggleW,34);
    CGFloat y=top+119,end=h-bottom-bh-2*pad,width=w-2*pad;
    if(!self.triggerBody.hidden){CGFloat total=MAX(1,end-y);CGFloat desired=[self.triggerBody sizeThatFits:CGSizeMake(width,CGFLOAT_MAX)].height;CGFloat th=MIN(MAX(64,desired),MAX(44,total*.38));self.triggerBody.frame=CGRectMake(pad,y,width,th);self.triggerBody.scrollEnabled=desired>th;y+=th+10;}
    CGFloat avail=MAX(1,end-y);
    if(self.otherBody.hidden)self.body.frame=CGRectMake(pad,y,width,avail);
    else if(w>=700){CGFloat left=(width-12)*.60;self.body.frame=CGRectMake(pad,y,left,avail);self.otherBody.frame=CGRectMake(pad+left+12,y,width-left-12,avail);}
    else{CGFloat primary=(avail-10)*.60;self.body.frame=CGRectMake(pad,y,width,MAX(1,primary));self.otherBody.frame=CGRectMake(pad,y+primary+10,width,MAX(1,avail-primary-10));}
    CGFloat bw=(w-3*pad)/2;self.previous.frame=CGRectMake(pad,h-bottom-bh-pad,bw,bh);self.next.frame=CGRectMake(2*pad+bw,h-bottom-bh-pad,bw,bh);
}
- (NSAttributedString *)panelText:(NSArray *)cues position:(NSInteger)p spot:(NSInteger)spot primary:(BOOL)primary {
    NSMutableAttributedString *text=[NSMutableAttributedString new];UIColor *white=[UIColor whiteColor],*muted=[UIColor lightGrayColor],*teal=[UIColor colorWithRed:.49 green:.85 blue:.80 alpha:1];
    void (^line)(NSString *,CGFloat,UIColor *,BOOL)=^(NSString *s,CGFloat size,UIColor *color,BOOL bold){[text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size],NSForegroundColorAttributeName:color}]];};
    line([NSString stringWithFormat:@"%@ SPOT %ld\n\n",primary?@"YOUR":@"OTHER",(long)spot],18,primary?teal:muted,YES);
    NSInteger n=cues.count;if(p>=n){line(n?@"Show complete.":@"No cues.",28,white,YES);return text;}
    NSDictionary *c=cues[p];NSString *action=SpotTitle(c,spot),*notes=SpotNotes(c,spot);
    if(action.length){line(@"CURRENT ACTION\n",14,muted,YES);line([action stringByAppendingString:@"\n\n"],primary?34:27,white,YES);}
    else {line(@"No new action at this cue.\n\n",primary?28:24,muted,YES);}
    if(notes.length){line(@"NOTES\n",14,muted,YES);line([notes stringByAppendingString:@"\n\n"],21,white,NO);}
    if(!action.length){for(NSInteger i=p-1;i>=0;i--){NSString *last=SpotTitle(cues[i],spot);if(last.length){line(@"LAST RECORDED ACTION (REFERENCE)\n",14,muted,YES);line([NSString stringWithFormat:@"Cue %ld · %@\n\n",(long)i+1,last],20,muted,NO);break;}}}
    BOOL found=NO;for(NSInteger i=p+1;i<n;i++){NSString *next=SpotTitle(cues[i],spot);if(next.length){line(@"UP NEXT FOR THIS SPOT\n",14,muted,YES);line([NSString stringWithFormat:@"Cue %ld · %@\n%@",(long)i+1,SectionName(cues[i]),next],21,muted,NO);found=YES;break;}}
    if(!found)line(@"No further actions for this spot.",18,muted,NO);return text;
}
- (void)render {
    NSArray *cues=self.sheet[@"cues"];NSInteger n=cues.count,p=MAX(0,MIN([self.sheet[@"position"] integerValue],n)),spot=Spot(self.sheet[@"mySpot"]);self.sheet[@"position"]=@(p);
    self.sectionLabel.text=p<n?SectionName(cues[p]):@" ";self.counter.text=p<n?[NSString stringWithFormat:@"CUE %ld OF %ld",(long)p+1,(long)n]:(n?@"SHOW COMPLETE":@"NO CUES");
    NSString *trigger=p<n?Str(cues[p][@"trigger"]):@"";
    self.triggerBody.hidden=!trigger.length;
    NSMutableAttributedString *triggerText=[[NSMutableAttributedString alloc] initWithString:@"SHARED TRIGGER / STANDBY\n" attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:14],NSForegroundColorAttributeName:[UIColor colorWithRed:.49 green:.85 blue:.80 alpha:1]}];
    [triggerText appendAttributedString:[[NSAttributedString alloc] initWithString:trigger attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:26],NSForegroundColorAttributeName:[UIColor whiteColor]}]];
    self.triggerBody.attributedText=triggerText;[self.triggerBody setContentOffset:CGPointZero animated:NO];
    self.body.attributedText=[self panelText:cues position:p spot:spot primary:YES];self.otherBody.attributedText=[self panelText:cues position:p spot:3-spot primary:NO];
    self.otherBody.hidden=![self.sheet[@"showOther"] boolValue];[self.otherToggle setTitle:self.otherBody.hidden?@"Show other":@"Hide other" forState:UIControlStateNormal];self.spotControl.selectedSegmentIndex=spot-1;
    [self.body setContentOffset:CGPointZero animated:NO];[self.otherBody setContentOffset:CGPointZero animated:NO];self.previous.enabled=p>0;self.next.enabled=p<n;self.previous.alpha=p>0?1:.5;self.next.alpha=p<n?1:.5;[self.view setNeedsLayout];[[CSStore shared] save];
}
- (void)changeSpot {self.sheet[@"mySpot"]=@(self.spotControl.selectedSegmentIndex+1);[self render];}
- (void)toggleOther {self.sheet[@"showOther"]=@(![self.sheet[@"showOther"] boolValue]);[self render];}
- (void)back {self.sheet[@"position"]=@(MAX(0,[self.sheet[@"position"] integerValue]-1));[self render];}
- (void)advance {self.sheet[@"position"]=@(MIN((NSInteger)[self.sheet[@"cues"] count],[self.sheet[@"position"] integerValue]+1));[self render];}
- (void)restart {Confirm(self,@"Restart show?",@"This returns to Cue 1.",^{self.sheet[@"position"]=@0;[self render];});}
- (void)jump {CSJump *v=[[CSJump alloc] initWithStyle:UITableViewStylePlain];v.cues=self.sheet[@"cues"];__weak CSShow *weakSelf=self;v.selected=^(NSInteger i){CSShow *s=weakSelf;if(s){s.sheet[@"position"]=@(i);[s render];}};UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:v];nav.modalPresentationStyle=UIModalPresentationFormSheet;[self presentViewController:nav animated:YES completion:nil];}
@end

static NSAttributedString *CueRowText(NSDictionary *cue,NSInteger number) {
    NSMutableAttributedString *text=[NSMutableAttributedString new];
    NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];paragraph.lineBreakMode=NSLineBreakByWordWrapping;paragraph.paragraphSpacing=4;
    void (^append)(NSString *,CGFloat,UIColor *,BOOL)=^(NSString *s,CGFloat size,UIColor *color,BOOL bold){
        if(text.length)[text appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:16]}]];
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size],NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:paragraph}]];
    };
    append([NSString stringWithFormat:@"Cue %ld",(long)number],20,Ink(),YES);
    NSString *trigger=Str(cue[@"trigger"]);if(trigger.length)append([@"Trigger / standby · " stringByAppendingString:trigger],18,Accent(),YES);
    for(NSInteger spot=1;spot<=2;spot++){
        NSString *action=SpotTitle(cue,spot),*notes=SpotNotes(cue,spot);
        if(action.length)append([NSString stringWithFormat:@"Spot %ld · %@",(long)spot,action],18,Ink(),YES);
        if(notes.length)append([NSString stringWithFormat:@"Spot %ld notes · %@",(long)spot,notes],16,[UIColor darkGrayColor],NO);
    }
    return text;
}
static CGFloat CueTextWidth(CGFloat tableWidth,BOOL editing){return MAX(40,tableWidth-(editing?144:72));}
static CGFloat CueTextHeight(NSAttributedString *text,CGFloat width){
    CGRect r=[text boundingRectWithSize:CGSizeMake(width,CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading context:nil];
    return ceil(r.size.height)+4;
}
@interface CSFullCueCell : UITableViewCell
@property(nonatomic,strong) UILabel *fullLabel;
@property(nonatomic,assign) CGFloat tableWidth;
@property(nonatomic,assign) BOOL cueEditing;
@end
@implementation CSFullCueCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if((self=[super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])){self.fullLabel=[UILabel new];self.fullLabel.numberOfLines=0;self.fullLabel.lineBreakMode=NSLineBreakByWordWrapping;[self.contentView addSubview:self.fullLabel];self.accessoryType=UITableViewCellAccessoryDisclosureIndicator;self.editingAccessoryType=UITableViewCellAccessoryNone;}return self;
}
- (void)layoutSubviews{[super layoutSubviews];CGFloat width=CueTextWidth(self.tableWidth,self.cueEditing);self.fullLabel.frame=CGRectMake(12,10,width,MAX(0,self.contentView.bounds.size.height-20));}
@end

@interface CSCues : UITableViewController
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,strong) NSMutableArray *starts;
@property(nonatomic,strong) UIBarButtonItem *addButton;
@end
@implementation CSCues
- (NSMutableArray *)cues{return self.sheet[@"cues"];}
- (void)viewDidLoad {[super viewDidLoad];self.title=self.sheet[@"name"];self.tableView.rowHeight=85;self.tableView.estimatedRowHeight=0;self.addButton=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addMenu)];self.navigationItem.rightBarButtonItems=@[self.addButton,self.editButtonItem];self.toolbarItems=@[[[UIBarButtonItem alloc] initWithTitle:@"Rename sheet" style:UIBarButtonItemStylePlain target:self action:@selector(rename)],[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],[[UIBarButtonItem alloc] initWithTitle:@"Show mode" style:UIBarButtonItemStyleDone target:self action:@selector(show)]];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:NO animated:animated];[self refresh];}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];[self.navigationController setToolbarHidden:YES animated:animated];}
- (void)refresh {self.starts=[NSMutableArray array];for(NSUInteger i=0;i<self.cues.count;i++)if(i==0||!SameSection(self.cues[i],self.cues[i-1]))[self.starts addObject:@(i)];[self.tableView reloadData];((UIBarButtonItem *)self.toolbarItems.lastObject).enabled=self.cues.count>0;UILabel *empty=[UILabel new];empty.text=@"No cues yet. Tap + to add Cue 1.";empty.textAlignment=NSTextAlignmentCenter;empty.textColor=[UIColor grayColor];empty.numberOfLines=0;self.tableView.backgroundView=self.cues.count?nil:empty;}
- (void)rename {AskName(self,@"Rename cue sheet",self.sheet[@"name"],^(NSString *name){self.sheet[@"name"]=name;self.title=name;[[CSStore shared] save];});}
- (void)show {if(!self.cues.count)return;[self setEditing:NO animated:NO];CSShow *vc=[CSShow new];vc.sheet=self.sheet;[self.navigationController pushViewController:vc animated:YES];}
- (void)addMenu {
    NSDictionary *last=self.cues.lastObject?:@{};NSInteger act=Act(last),scene=Scene(last),spot=Spot(self.sheet[@"mySpot"]);
    if(!self.cues.count){[self editCueAt:NSNotFound defaults:@{@"act":@1,@"scene":@1,@"spot":@(spot)}];return;}
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Add to cue sheet" message:@"Choose a section, or change the numbers in the editor." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"Add cue to %@",SectionName(last)] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self editCueAt:NSNotFound defaults:@{@"act":@(act),@"scene":@(scene),@"spot":@(spot)}];}]];
    if(scene<999)[a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"New scene · Act %ld, Scene %ld",(long)act,(long)scene+1] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self editCueAt:NSNotFound defaults:@{@"act":@(act),@"scene":@(scene+1),@"spot":@(spot)}];}]];
    if(act<999)[a addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"New act · Act %ld",(long)act+1] style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self editCueAt:NSNotFound defaults:@{@"act":@(act+1),@"scene":@1,@"spot":@(spot)}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Choose act / scene" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self editCueAt:NSNotFound defaults:@{@"act":@(act),@"scene":@(scene),@"spot":@(spot)}];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.barButtonItem=self.addButton;[self presentViewController:a animated:YES completion:nil];
}
- (void)editCueAt:(NSUInteger)index defaults:(NSDictionary *)defaults {
    CSEditor *vc=[CSEditor new];vc.defaults=defaults;if(index!=NSNotFound)vc.cue=self.cues[index];__weak CSCues *weakSelf=self;
    vc.completion=^(NSDictionary *cue,BOOL following){
        CSCues *s=weakSelf;if(!s)return;
        NSInteger oldPosition=[s.sheet[@"position"] integerValue];id current=oldPosition>=0&&oldPosition<(NSInteger)s.cues.count?s.cues[oldPosition]:nil;
        if(index==NSNotFound){[s.cues addObject:[cue mutableCopy]];SortCues(s.cues);}
        else if(index<s.cues.count){NSDictionary *old=s.cues[index];BOOL changed=!SameSection(old,cue);if(changed&&following){for(NSUInteger i=index+1;i<s.cues.count&&SameSection(old,s.cues[i]);i++){NSMutableDictionary *c=s.cues[i];c[@"act"]=cue[@"act"];c[@"scene"]=cue[@"scene"];}}
            NSMutableDictionary *replacement=[cue mutableCopy];s.cues[index]=replacement;if(current==old)current=replacement;if(changed)SortCues(s.cues);
        }
        NSUInteger newPosition=current?[s.cues indexOfObjectIdenticalTo:current]:NSNotFound;s.sheet[@"position"]=@(newPosition!=NSNotFound?newPosition:MIN(MAX(0,oldPosition),(NSInteger)s.cues.count));
        [[CSStore shared] save];[s refresh];
    };
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:vc];nav.modalPresentationStyle=UIModalPresentationFormSheet;nav.navigationBar.tintColor=Accent();[self presentViewController:nav animated:YES completion:nil];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t{return self.starts.count;}
- (NSInteger)start:(NSInteger)section{return [self.starts[section] integerValue];}
- (NSInteger)end:(NSInteger)section{return section+1<(NSInteger)self.starts.count?[self start:section+1]:(NSInteger)self.cues.count;}
- (NSInteger)global:(NSIndexPath *)p{return [self start:p.section]+p.row;}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return [self end:section]-[self start:section];}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)section{return SectionName(self.cues[[self start:section]]);}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p{
    NSInteger i=[self global:p];NSAttributedString *text=CueRowText(self.cues[i],i+1);
    return MAX(54,CueTextHeight(text,CueTextWidth(t.bounds.size.width,self.isEditing))+24);
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    CSFullCueCell *c=[t dequeueReusableCellWithIdentifier:@"fullCue"];if(!c)c=[[CSFullCueCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"fullCue"];
    NSInteger i=[self global:path];c.fullLabel.attributedText=CueRowText(self.cues[i],i+1);c.tableWidth=t.bounds.size.width;c.cueEditing=self.isEditing;[c setNeedsLayout];return c;
}
- (void)setEditing:(BOOL)editing animated:(BOOL)animated{[super setEditing:editing animated:animated];[self.tableView reloadData];}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator{
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];[coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context){[self.tableView reloadData];}];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{[t deselectRowAtIndexPath:p animated:YES];[self editCueAt:[self global:p] defaults:nil];}
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)p{return YES;}
- (NSIndexPath *)tableView:(UITableView *)t targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)source toProposedIndexPath:(NSIndexPath *)proposed {if(source.section==proposed.section)return proposed;NSInteger count=[self tableView:t numberOfRowsInSection:source.section];return [NSIndexPath indexPathForRow:proposed.section<source.section?0:MAX(0,count-1) inSection:source.section];}
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to{if(from.section!=to.section)return;NSInteger a=[self global:from],b=[self global:to];id cue=self.cues[a];[self.cues removeObjectAtIndex:a];[self.cues insertObject:cue atIndex:b];self.sheet[@"position"]=@0;[[CSStore shared] save];[t reloadData];}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p{if(style==UITableViewCellEditingStyleDelete){NSInteger i=[self global:p];Confirm(self,@"Delete cue?",@"Remaining cues will be renumbered and show progress reset.",^{[self.cues removeObjectAtIndex:i];self.sheet[@"position"]=@0;[[CSStore shared] save];[self refresh];});}}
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
