#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dispatch/dispatch.h>
#import <arpa/inet.h>
#import <AVFoundation/AVFoundation.h>
#import <float.h>
#import <CommonCrypto/CommonDigest.h>
#import "CSInkGesture.h"
#import "CSCueNavigation.h"
#import "CSSwipe.h"
#import "CSScene.h"
#import "CSLayout.h"
#import "CSActPlan.h"
#import "CSEntrance.h"

static NSString * const StoreKey = @"CueSheet.Library.v1";
// The UI owns mutable data. Only isolated snapshots are passed to the writer queue.
static id CopyTree(id value,BOOL mutable){
    if([value isKindOfClass:[NSDictionary class]]){NSMutableDictionary *d=[NSMutableDictionary dictionaryWithCapacity:[value count]];for(id key in value)d[key]=CopyTree(value[key],mutable);return mutable?d:[d copy];}
    if([value isKindOfClass:[NSArray class]]){NSMutableArray *a=[NSMutableArray arrayWithCapacity:[value count]];for(id item in value)[a addObject:CopyTree(item,mutable)];return mutable?a:[a copy];}
    return [value copy];
}
static dispatch_queue_t SaveQueue(void){static dispatch_queue_t q;static dispatch_once_t token;dispatch_once(&token,^{q=dispatch_queue_create("uk.co.ryvor.cuesheet.save",DISPATCH_QUEUE_SERIAL);});return q;}
static void PersistSnapshot(NSString *key,id snapshot){dispatch_async(SaveQueue(),^{@autoreleasepool{[[NSUserDefaults standardUserDefaults] setObject:snapshot forKey:key];[[NSUserDefaults standardUserDefaults] synchronize];}});}
static NSString *ProgressKey(NSDictionary *sheet){return [@"CueSheet.Progress.v2." stringByAppendingString:sheet[@"syncID"]?:@""];}
static NSString *ProgressEpoch(NSDictionary *sheet){return sheet[@"progressEpoch"]?:sheet[@"syncID"]?:@"";}
static void InvalidateProgressEpoch(NSMutableDictionary *sheet){sheet[@"progressEpoch"]=[[NSUUID UUID] UUIDString];}
static void SaveProgress(NSDictionary *sheet){
    if(![sheet[@"syncID"] length])return;NSString *key=ProgressKey(sheet);
    NSMutableDictionary *state=[@{@"epoch":ProgressEpoch(sheet),@"position":sheet[@"position"]?:@0,@"mySpot":sheet[@"mySpot"]?:@1,@"showOther":sheet[@"showOther"]?:@YES} mutableCopy];
    if(sheet[@"actBreak"])state[@"actBreak"]=sheet[@"actBreak"];
    NSUserDefaults *d=[NSUserDefaults standardUserDefaults];if(![[d dictionaryForKey:key] isEqual:state])[d setObject:state forKey:key];
}
static void LoadProgress(NSMutableDictionary *sheet){
    NSDictionary *state=[[NSUserDefaults standardUserDefaults] dictionaryForKey:ProgressKey(sheet)];if(![state[@"epoch"] isEqual:ProgressEpoch(sheet)])return;
    for(NSString *key in @[@"position",@"mySpot",@"showOther",@"actBreak"]){if([state[key] isKindOfClass:[NSNumber class]])sheet[key]=state[key];else if([key isEqual:@"actBreak"])[sheet removeObjectForKey:key];}
}

static NSString * const ThemeKey=@"CueSheet.Appearance.dark";
static NSString * const ActiveShowKey=@"CueSheet.ActiveShow";
static BOOL Dark(void){NSUserDefaults *d=[NSUserDefaults standardUserDefaults];return [d objectForKey:ThemeKey]?[d boolForKey:ThemeKey]:YES;}
static UIColor *RGB(unsigned int hex){return [UIColor colorWithRed:((hex>>16)&255)/255.0 green:((hex>>8)&255)/255.0 blue:(hex&255)/255.0 alpha:1];}
// Neutral surfaces, one teal accent, reserved red for destructive actions.
static UIColor *Ink(void){return RGB(Dark()?0xF0F2F3:0x20262B);}
static UIColor *Muted(void){return RGB(Dark()?0xB2B8BD:0x58636D);}
static UIColor *Accent(void){return RGB(Dark()?0x7CD8CC:0x17686D);}
static UIColor *ActionFill(void){return RGB(0x21676D);}
static UIColor *DestructiveFill(void){return RGB(0xBC3041);}
static UIColor *Canvas(void){return RGB(Dark()?0x141719:0xF2F4F5);}
static UIColor *Surface(void){return RGB(Dark()?0x202427:0xFFFFFF);}
static UIColor *Raised(void){return RGB(Dark()?0x2C3236:0xE5EAEC);}
static UIColor *Border(void){return RGB(Dark()?0x3C444A:0xC8D0D5);}
static void ThemeSurface(UIView *v,UIColor *color){v.backgroundColor=color;v.layer.cornerRadius=CSRadius;v.layer.borderWidth=1;v.layer.borderColor=Border().CGColor;}
static void ThemeButton(UIButton *b,BOOL primary){ThemeSurface(b,primary?ActionFill():Raised());b.layer.borderColor=(primary?ActionFill():Border()).CGColor;[b setTitleColor:primary?[UIColor whiteColor]:Ink() forState:UIControlStateNormal];[b setTitleColor:primary?RGB(0xD0E3E4):Muted() forState:UIControlStateDisabled];b.titleLabel.font=[UIFont boldSystemFontOfSize:17];b.titleLabel.adjustsFontSizeToFitWidth=YES;b.titleLabel.minimumScaleFactor=.65;b.contentEdgeInsets=UIEdgeInsetsMake(0,8,0,8);}
static void ThemeSearch(UISearchBar *b){b.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;b.barTintColor=Canvas();b.tintColor=Accent();b.keyboardAppearance=Dark()?UIKeyboardAppearanceDark:UIKeyboardAppearanceDefault;}
static void ApplyChrome(UINavigationController *nav){
    nav.navigationBar.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;nav.navigationBar.barTintColor=Surface();nav.navigationBar.tintColor=Accent();
    nav.navigationBar.titleTextAttributes=@{NSForegroundColorAttributeName:Ink()};nav.toolbar.barStyle=Dark()?UIBarStyleBlack:UIBarStyleDefault;nav.toolbar.barTintColor=Surface();nav.toolbar.tintColor=Accent();nav.view.backgroundColor=Canvas();
}
static void ThemeField(UITextField *f){
    f.keyboardAppearance=Dark()?UIKeyboardAppearanceDark:UIKeyboardAppearanceDefault;f.textColor=Ink();f.tintColor=Accent();
    f.borderStyle=UITextBorderStyleNone;ThemeSurface(f,Surface());f.leftView=[[UIView alloc] initWithFrame:CGRectMake(0,0,CSGap,1)];f.leftViewMode=UITextFieldViewModeAlways;f.rightView=[[UIView alloc] initWithFrame:CGRectMake(0,0,CSGap,1)];f.rightViewMode=UITextFieldViewModeAlways;
    if(f.placeholder.length)f.attributedPlaceholder=[[NSAttributedString alloc] initWithString:f.placeholder attributes:@{NSForegroundColorAttributeName:Muted()}];
}
static void ThemeNotes(UITextView *v){ThemeSurface(v,Surface());v.textColor=Ink();v.tintColor=Accent();v.keyboardAppearance=Dark()?UIKeyboardAppearanceDark:UIKeyboardAppearanceDefault;v.textContainerInset=UIEdgeInsetsMake(CSGap,CSGap,CSGap,CSGap);v.textContainer.lineFragmentPadding=0;}
static void ThemeCell(UITableViewCell *c){
    if([c.reuseIdentifier isEqual:@"fullCue"]){c.backgroundColor=Surface();c.contentView.backgroundColor=Surface();}
    else if(![c.reuseIdentifier isEqual:@"fold"])c.backgroundColor=Surface();
    c.textLabel.textColor=Ink();c.detailTextLabel.textColor=Muted();c.tintColor=Accent();c.layoutMargins=UIEdgeInsetsMake(0,CSPad,0,CSPad);c.separatorInset=UIEdgeInsetsMake(0,CSPad,0,CSPad);if(![c.reuseIdentifier isEqual:@"fold"]&&![c.reuseIdentifier isEqual:@"fullCue"]){c.textLabel.font=[UIFont boldSystemFontOfSize:18];c.detailTextLabel.font=[UIFont systemFontOfSize:14];}
    UIView *selected=[UIView new];selected.backgroundColor=Raised();c.selectedBackgroundView=selected;
}
@interface CSThemedTable : UITableViewController
@end
@implementation CSThemedTable
- (void)applyTheme{self.tableView.backgroundColor=Canvas();self.tableView.separatorColor=Border();self.tableView.separatorInset=UIEdgeInsetsMake(0,CSPad,0,CSPad);self.tableView.layoutMargins=UIEdgeInsetsMake(0,CSPad,0,CSPad);self.tableView.indicatorStyle=Dark()?UIScrollViewIndicatorStyleWhite:UIScrollViewIndicatorStyleBlack;self.tableView.tintColor=Accent();ApplyChrome(self.navigationController);}
- (void)viewDidLoad{[super viewDidLoad];[self applyTheme];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self applyTheme];}
- (void)tableView:(UITableView *)t willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)p{ThemeCell(cell);}
- (void)tableView:(UITableView *)t willDisplayHeaderView:(UIView *)view forSection:(NSInteger)section{if([view isKindOfClass:[UITableViewHeaderFooterView class]]){UITableViewHeaderFooterView *h=(UITableViewHeaderFooterView *)view;h.tintColor=Canvas();h.contentView.backgroundColor=Canvas();h.textLabel.textColor=Muted();}}
@end
static NSString *Clean(NSString *s) { return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @""; }
static NSString * const BackupKey = @"CueSheet.Library.before1.1";
static NSInteger Num(id value, NSInteger fallback) { NSInteger n=[value respondsToSelector:@selector(integerValue)]?[value integerValue]:fallback;return n>0?MIN(n,999):fallback; }
static NSInteger Spot(id value) { return Num(value,2)==1?1:2; }
static NSString *Str(id value) { return [value isKindOfClass:[NSString class]]?value:@""; }
static NSInteger Act(NSDictionary *c) {return Num(c[@"act"],1);}
static NSString *SceneText(id value){
    if([value isKindOfClass:[NSNumber class]])return [value stringValue];
    return [value isKindOfClass:[NSString class]]?value:@"";
}
static id ParseScene(id value){
    NSString *raw=[Clean(SceneText(value)) uppercaseString];const char *bytes=[raw UTF8String];if(!CSSceneValid(bytes))return nil;
    if(CSSceneNumeric(bytes)){NSInteger n=[raw integerValue];return n>=1&&n<=999?@(n):nil;}return raw;
}
static id Scene(NSDictionary *c){return ParseScene(c[@"scene"])?:@1;}
static NSString *SceneNumber(NSDictionary *c){return SceneText(Scene(c));}
static BOOL ValidSceneValue(id value){id normalized=ParseScene(value);return normalized&&[normalized isEqual:value];}
static NSString *SectionName(NSDictionary *c) {return [NSString stringWithFormat:@"Act %ld · Scene %@",(long)Act(c),SceneNumber(c)];}
static NSString *SceneKey(NSDictionary *cue){return [NSString stringWithFormat:@"%ld/%@",(long)Act(cue),SceneNumber(cue)];}
static NSString *SceneLabel(NSDictionary *sheet,NSDictionary *cue){return Str(sheet[@"sceneNames"][SceneKey(cue)]);}
static NSString *NamedSection(NSDictionary *sheet,NSDictionary *cue){NSString *label=SceneLabel(sheet,cue);return label.length?[NSString stringWithFormat:@"%@ · %@",SectionName(cue),label]:SectionName(cue);}
static BOOL SameSection(NSDictionary *a,NSDictionary *b) {return Act(a)==Act(b)&&[Scene(a) isEqual:Scene(b)];}
static const NSInteger MaxPositions=24;
static NSInteger PositionCount(NSDictionary *sheet){return MAX(1,MIN(MaxPositions,Num(sheet[@"quantity"],2)));}
static NSInteger SelectedPosition(NSDictionary *sheet){return MAX(1,MIN(PositionCount(sheet),Num(sheet[@"mySpot"],1)));}
static NSString *PositionType(NSDictionary *sheet){NSString *s=Clean(Str(sheet[@"positionType"]));return s.length?s:@"Follow Spot";}
static NSDictionary *CrewSlot(NSDictionary *sheet,NSInteger index){id slot=sheet[@"crew"][[NSString stringWithFormat:@"%ld",(long)index]];return [slot isKindOfClass:[NSDictionary class]]?slot:@{};}
static BOOL CrewMode(NSDictionary *sheet){return [sheet[@"crew"] isKindOfClass:[NSDictionary class]]&&[sheet[@"crew"] count]>0;}
static NSString *PositionName(NSDictionary *sheet,NSInteger index){NSDictionary *slot=CrewSlot(sheet,index);NSString *name=Clean(Str(slot[@"name"]));return name.length?name:[NSString stringWithFormat:@"%@ %ld",PositionType(sheet),(long)index];}
static NSString *PositionPerson(NSDictionary *sheet,NSInteger index){return Clean(Str(CrewSlot(sheet,index)[@"person"]));}
static NSString *PositionDisplay(NSDictionary *sheet,NSInteger index){NSString *person=PositionPerson(sheet,index),*name=PositionName(sheet,index);return person.length?[NSString stringWithFormat:@"%@ · %@",name,person]:name;}
static NSDictionary *PositionFields(NSDictionary *sheet,NSInteger index){NSDictionary *slot=CrewSlot(sheet,index);if([slot[@"fields"] isKindOfClass:[NSDictionary class]])return slot[@"fields"];if([[PositionName(sheet,index) lowercaseString] rangeOfString:@"spot"].location!=NSNotFound)return @{@"Edge":@[@"Soft",@"Hard"],@"Shot size":@[@"Full body",@"Three-quarter",@"Waist up",@"Shoulders",@"Headshot"]};return @{};}
static NSDictionary *PositionDefaults(NSDictionary *sheet,NSInteger index){NSDictionary *slot=CrewSlot(sheet,index),*fields=PositionFields(sheet,index);id saved=slot[@"defaults"];NSMutableDictionary *out=[NSMutableDictionary dictionary];if([saved isKindOfClass:[NSDictionary class]])for(NSString *key in saved){id choices=fields[key];if([choices isKindOfClass:[NSArray class]]&&[choices containsObject:saved[key]])out[key]=saved[key];}return out;}
static NSDictionary *PositionValues(NSDictionary *cue,NSInteger index){id v=cue[@"positions"][[NSString stringWithFormat:@"%ld",(long)index]][@"values"];return [v isKindOfClass:[NSDictionary class]]?v:@{};}
static NSString *VariableSummary(NSDictionary *sheet,NSDictionary *cue,NSInteger index){NSDictionary *values=PositionValues(cue,index),*fields=PositionFields(sheet,index);NSMutableArray *out=[NSMutableArray array];for(NSString *name in [[fields allKeys] sortedArrayUsingSelector:@selector(compare:)]){NSString *value=Str(values[name]);if(value.length)[out addObject:[NSString stringWithFormat:@"%@: %@",name,value]];}return [out componentsJoinedByString:@" · "];}
static BOOL PositionAssigned(NSDictionary *cue,NSInteger i){NSDictionary *v=cue[@"positions"][[NSString stringWithFormat:@"%ld",(long)i]];if(v[@"assigned"])return [v[@"assigned"] boolValue];return Str(v[@"action"]).length||Str(v[@"notes"]).length||[v[@"values"] count];}
static BOOL PositionExplicit(NSDictionary *cue,NSInteger i){return cue[@"positions"][[NSString stringWithFormat:@"%ld",(long)i]][@"assigned"]!=nil;}
static BOOL ShowOtherPositions(NSDictionary *sheet){return !CrewMode(sheet)&&PositionCount(sheet)>1&&[sheet[@"showOther"] boolValue];}

static NSString *PositionKey(NSInteger index){return [NSString stringWithFormat:@"%ld",(long)index];}
static NSInteger CompareSection(NSDictionary *a,NSDictionary *b){if(Act(a)!=Act(b))return Act(a)<Act(b)?-1:1;return CSSceneCompare([SceneNumber(a) UTF8String],[SceneNumber(b) UTF8String]);}
static void SortCues(NSMutableArray *cues){[cues sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a,id b){return (NSComparisonResult)CompareSection(a,b);}];}
static NSMutableDictionary *NewSheet(NSString *name){return [@{@"name":name,@"cues":[NSMutableArray array],@"position":@0,@"mySpot":@2,@"showOther":@YES,@"schema":@7,@"syncID":[[NSUUID UUID] UUIDString].lowercaseString,@"positionType":@"",@"quantity":@0,@"showType":@"",@"showYear":@"",@"collapsedActs":@[],@"collapsedScenes":@[],@"sceneNames":@{},@"scenePlan":@[],@"actCount":@2,@"liveSync":@NO} mutableCopy];}
static NSMutableDictionary *NormalizedPositions(NSDictionary *cue,NSInteger defaultSpot){
    NSMutableDictionary *positions=[NSMutableDictionary dictionary];
    if([cue[@"positions"] isKindOfClass:[NSDictionary class]]){
        NSDictionary *old=cue[@"positions"];
        for(NSString *key in old){if(![key isKindOfClass:[NSString class]])continue;NSInteger n=[key integerValue];if(n<1||n>MaxPositions)continue;NSDictionary *v=old[key];if(![v isKindOfClass:[NSDictionary class]])continue;NSMutableDictionary *p=[@{@"action":Str(v[@"action"]),@"notes":Str(v[@"notes"])} mutableCopy];if([v[@"assigned"] isKindOfClass:[NSNumber class]])p[@"assigned"]=@([v[@"assigned"] boolValue]);if([v[@"values"] isKindOfClass:[NSDictionary class]]&&[v[@"values"] count])p[@"values"]=CopyTree(v[@"values"],YES);positions[PositionKey(n)]=p;}
    }else{
        NSInteger primary=cue[@"spot"]?Spot(cue[@"spot"]):defaultSpot;
        positions[PositionKey(primary)]=[@{@"action":Str(cue[@"title"]),@"notes":Str(cue[@"notes"])} mutableCopy];
        positions[PositionKey(3-primary)]=[@{@"action":Str(cue[@"otherTitle"]),@"notes":Str(cue[@"otherNotes"])} mutableCopy];
    }
    return positions;
}
static NSInteger EntranceIndex(NSDictionary *cue){return MAX(0,CSEntranceIndex([Str(cue[@"entrance"]) UTF8String]));}
static NSString *EntranceLabel(NSDictionary *cue){return [NSString stringWithUTF8String:CSEntries[EntranceIndex(cue)].label];}
static NSMutableDictionary *NormalizeCue(NSDictionary *cue,NSInteger defaultSpot){
    NSMutableDictionary *result=[@{@"trigger":Str(cue[@"trigger"]),@"act":@(Act(cue)),@"scene":Scene(cue),@"positions":NormalizedPositions(cue,defaultSpot)} mutableCopy];
    NSInteger entrance=EntranceIndex(cue);if(entrance)result[@"entrance"]=[NSString stringWithUTF8String:CSEntries[entrance].key];return result;
}
// The catalogue is independent of cue membership. Numeric scenes retain their original wire type.
static NSArray *ScenePlan(NSDictionary *sheet){
    NSMutableDictionary *unique=[NSMutableDictionary dictionary];
    for(NSArray *items in @[sheet[@"scenePlan"]?:@[],sheet[@"cues"]?:@[]]){
        if(![items isKindOfClass:[NSArray class]])continue;
        for(id item in items){if(![item isKindOfClass:[NSDictionary class]])continue;id scene=ParseScene(item[@"scene"]);if(!scene)continue;NSDictionary *section=@{@"act":@(Act(item)),@"scene":scene};unique[SceneKey(section)]=section;}
    }
    return [[unique allValues] sortedArrayUsingComparator:^NSComparisonResult(id a,id b){return (NSComparisonResult)CompareSection(a,b);}];
}
// Explicit count includes acts with no scenes; legacy sheets derive it from existing sections.
static NSInteger RequiredActs(NSDictionary *sheet){NSInteger last=1;for(NSDictionary *section in ScenePlan(sheet))last=MAX(last,Act(section));return last;}
static NSInteger ActCount(NSDictionary *sheet){return CSActCount((int)Num(sheet[@"actCount"],1),(int)RequiredActs(sheet));}
static NSArray *ScenesForAct(NSDictionary *sheet,NSInteger act){NSMutableArray *rows=[NSMutableArray array];for(NSDictionary *section in ScenePlan(sheet))if(Act(section)==act)[rows addObject:section];return rows;}
static NSUInteger SceneCueCount(NSDictionary *sheet,NSDictionary *section){NSUInteger count=0;for(NSDictionary *cue in sheet[@"cues"])if(SameSection(cue,section))count++;return count;}
static NSString *SpotTitle(NSDictionary *c,NSInteger spot){return Str(c[@"positions"][PositionKey(spot)][@"action"]);}
static NSString *SpotNotes(NSDictionary *c,NSInteger spot){return Str(c[@"positions"][PositionKey(spot)][@"notes"]);}
static NSString *CueSummary(NSDictionary *cue,NSDictionary *sheet){NSString *trigger=Str(cue[@"trigger"]);if(trigger.length)return trigger;for(NSInteger i=1;i<=PositionCount(sheet);i++){NSString *a=SpotTitle(cue,i);if(a.length)return a;}return @"Cue";}
static NSString *LastAction(NSArray *cues,NSDictionary *destination,NSInteger spot){
    // Stable ordering means a new cue goes after all existing cues in its destination section.
    for(NSInteger i=(NSInteger)cues.count-1;i>=0;i--){NSDictionary *cue=cues[i];if(CompareSection(cue,destination)>0)continue;NSString *a=SpotTitle(cue,spot);if(a.length&&(!PositionExplicit(cue,spot)||PositionAssigned(cue,spot)))return a;}
    return @"";
}
static void Alert(UIViewController *vc,NSString *title,NSString *message){UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];[a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];[vc presentViewController:a animated:YES completion:nil];}

@interface CSStore : NSObject
@property(nonatomic,strong) NSMutableArray *sheets;
@property(nonatomic,assign) BOOL pendingSave;
+ (instancetype)shared;
- (void)save;
- (void)flush;
@end
static CSStore *store;
static dispatch_once_t once;
@implementation CSStore
+ (instancetype)shared {
    dispatch_once(&once, ^{
        store=[CSStore new]; store.sheets=[NSMutableArray array];
        NSUserDefaults *defaults=[NSUserDefaults standardUserDefaults];
        NSArray *saved=[defaults arrayForKey:StoreKey];
        BOOL legacy=NO,upgrade=NO,metadataUpgrade=NO,syncUpgrade=NO,sceneUpgrade=NO,actUpgrade=NO;
        for(id item in saved)if([item isKindOfClass:[NSDictionary class]]){if(!item[@"schema"])legacy=YES;if([item[@"schema"] integerValue]<3)upgrade=YES;if([item[@"schema"] integerValue]<4)metadataUpgrade=YES;if([item[@"schema"] integerValue]<5)syncUpgrade=YES;if([item[@"schema"] integerValue]<6)sceneUpgrade=YES;if([item[@"schema"] integerValue]<7)actUpgrade=YES;}
        if(legacy && ![defaults objectForKey:BackupKey]){[defaults setObject:saved forKey:BackupKey];[defaults synchronize];}
        if(upgrade && ![defaults objectForKey:@"CueSheet.Library.before1.2"]){[defaults setObject:saved forKey:@"CueSheet.Library.before1.2"];[defaults synchronize];}
        if(metadataUpgrade && ![defaults objectForKey:@"CueSheet.Library.before1.3"]){[defaults setObject:saved forKey:@"CueSheet.Library.before1.3"];[defaults synchronize];}
        if(syncUpgrade && ![defaults objectForKey:@"CueSheet.Library.before1.4"]){[defaults setObject:saved forKey:@"CueSheet.Library.before1.4"];[defaults synchronize];}
        if(sceneUpgrade&&![defaults objectForKey:@"CueSheet.Library.before1.12"]){[defaults setObject:saved forKey:@"CueSheet.Library.before1.12"];}
        if(actUpgrade&&![defaults objectForKey:@"CueSheet.Library.before1.14"]){[defaults setObject:saved forKey:@"CueSheet.Library.before1.14"];}
        for (NSDictionary *item in saved) {
            if (![item isKindOfClass:[NSDictionary class]] || ![item[@"name"] isKindOfClass:[NSString class]] || ![item[@"cues"] isKindOfClass:[NSArray class]]) continue;
            NSMutableDictionary *sheet=NewSheet(item[@"name"]);
            NSInteger legacySpot=[item[@"name"] rangeOfString:@"spot 1" options:NSCaseInsensitiveSearch].location!=NSNotFound?1:2;
            if([item[@"syncID"] isKindOfClass:[NSString class]]&&[item[@"syncID"] length])sheet[@"syncID"]=item[@"syncID"];
            if([item[@"syncServer"] isKindOfClass:[NSString class]])sheet[@"syncServer"]=item[@"syncServer"];
            if([item[@"syncRevision"] isKindOfClass:[NSNumber class]])sheet[@"syncRevision"]=item[@"syncRevision"];
            if([item[@"syncBaseline"] isKindOfClass:[NSDictionary class]])sheet[@"syncBaseline"]=item[@"syncBaseline"];
            sheet[@"liveSync"]=@([item[@"liveSync"] boolValue]);if([item[@"crew"] isKindOfClass:[NSDictionary class]])sheet[@"crew"]=CopyTree(item[@"crew"],YES);
            sheet[@"showType"]=Str(item[@"showType"]);
            sheet[@"showYear"]=Str(item[@"showYear"]);
            if([item[@"createdAt"] isKindOfClass:[NSDate class]])sheet[@"createdAt"]=item[@"createdAt"];
            for(NSString *key in @[@"collapsedActs",@"collapsedScenes"]){NSMutableArray *valid=[NSMutableArray array];if([item[key] isKindOfClass:[NSArray class]])for(id v in item[key])if([v isKindOfClass:[NSString class]])[valid addObject:v];sheet[key]=valid;}
            if([item[@"sceneNames"] isKindOfClass:[NSDictionary class]]){NSMutableDictionary *names=[NSMutableDictionary dictionary];for(id key in item[@"sceneNames"]){id value=item[@"sceneNames"][key];if([key isKindOfClass:[NSString class]]&&[value isKindOfClass:[NSString class]])names[key]=value;}sheet[@"sceneNames"]=names;}
            sheet[@"positionType"]=PositionType(item);
            sheet[@"quantity"]=@(PositionCount(item));
            sheet[@"mySpot"]=@(item[@"mySpot"]?SelectedPosition(item):MIN(legacySpot,PositionCount(sheet)));
            sheet[@"showOther"]=item[@"showOther"]?@([item[@"showOther"] boolValue]):@YES;
            for (NSDictionary *cue in item[@"cues"]) {
                if ([cue isKindOfClass:[NSDictionary class]]) {
                    [sheet[@"cues"] addObject:NormalizeCue(cue,legacySpot)];
                }
            }
            if([item[@"scenePlan"] isKindOfClass:[NSArray class]])sheet[@"scenePlan"]=item[@"scenePlan"];sheet[@"scenePlan"]=ScenePlan(sheet);sheet[@"actCount"]=@(CSActCount((int)Num(item[@"actCount"],1),(int)RequiredActs(sheet)));
            NSInteger pos=[item[@"position"] respondsToSelector:@selector(integerValue)]?[item[@"position"] integerValue]:0;
            sheet[@"position"]=@(MAX(0,MIN(pos,(NSInteger)[sheet[@"cues"] count])));
            if([item[@"actBreak"] isKindOfClass:[NSNumber class]])sheet[@"actBreak"]=item[@"actBreak"];
            if([item[@"ink"] isKindOfClass:[NSDictionary class]])sheet[@"ink"]=item[@"ink"];
            if([item[@"progressEpoch"] isKindOfClass:[NSString class]])sheet[@"progressEpoch"]=item[@"progressEpoch"];LoadProgress(sheet);sheet[@"position"]=@(MAX(0,MIN([sheet[@"position"] integerValue],(NSInteger)[sheet[@"cues"] count])));sheet[@"mySpot"]=@(SelectedPosition(sheet));
            [store.sheets addObject:sheet];
        }
        if(upgrade||metadataUpgrade||syncUpgrade||sceneUpgrade||actUpgrade)[store save];
    }); return store;
}
- (void)save {
    if(self.pendingSave)return;self.pendingSave=YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.12*NSEC_PER_SEC)),dispatch_get_main_queue(),^{[self flush];});
}
- (void)flush {if(!self.pendingSave)return;self.pendingSave=NO;PersistSnapshot(StoreKey,CopyTree(self.sheets,NO));}
@end


static NSString * const HistoryKey=@"CueSheet.EditHistory.v1";
static NSString * const LibraryHistory=@"library";
static const NSUInteger HistoryLimit=30;
static id HistoryCopy(id value){return CopyTree(value,YES);}
static NSMutableDictionary *HistoryState(void){
    static NSMutableDictionary *state;static dispatch_once_t token;dispatch_once(&token,^{id saved=[[NSUserDefaults standardUserDefaults] dictionaryForKey:HistoryKey];state=saved?HistoryCopy(saved):[NSMutableDictionary dictionary];if(![state isKindOfClass:[NSMutableDictionary class]])state=[NSMutableDictionary dictionary];});return state;
}
static NSMutableDictionary *HistoryScope(NSString *scope){
    NSMutableDictionary *state=HistoryState();NSMutableDictionary *h=state[scope];
    if(![h isKindOfClass:[NSMutableDictionary class]]){h=[NSMutableDictionary dictionary];state[scope]=h;}
    for(NSString *key in @[@"undo",@"redo"])if(![h[key] isKindOfClass:[NSMutableArray class]])h[key]=[NSMutableArray array];return h;
}
static NSMutableArray *HistoryStack(NSString *scope,BOOL redo){return HistoryScope(scope)[redo?@"redo":@"undo"];}
static BOOL HistoryPending=NO;
static void FlushHistory(void){
    if(!HistoryPending)return;HistoryPending=NO;
    // Entries are immutable after insertion. Copy only the stack containers on the UI thread.
    NSMutableDictionary *snapshot=[NSMutableDictionary dictionary];NSDictionary *state=HistoryState();
    for(NSString *scope in state){NSDictionary *h=state[scope];snapshot[scope]=[@{@"undo":[h[@"undo"] mutableCopy]?:[NSMutableArray array],@"redo":[h[@"redo"] mutableCopy]?:[NSMutableArray array]} mutableCopy];}
    dispatch_async(SaveQueue(),^{@autoreleasepool{
        // Estimate serialized entry sizes once, then trim oldest entries before writing.
        NSMutableArray *entries=[NSMutableArray array];NSUInteger total=0;
        for(NSString *scope in snapshot)for(NSString *key in @[@"undo",@"redo"]){NSMutableArray *a=snapshot[scope][key];for(NSDictionary *entry in a){NSData *d=[NSPropertyListSerialization dataWithPropertyList:entry format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];NSUInteger size=d.length;total+=size;[entries addObject:@{@"stack":a,@"entry":entry,@"size":@(size),@"time":entry[@"time"]?:@0}];}}
        [entries sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"time"] compare:b[@"time"]];}];
        for(NSDictionary *item in entries){if(total<=5*1024*1024)break;NSMutableArray *a=item[@"stack"];[a removeObjectIdenticalTo:item[@"entry"]];total-=[item[@"size"] unsignedIntegerValue];}
        NSData *data=[NSPropertyListSerialization dataWithPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        if(data&&data.length<=6*1024*1024){NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setObject:snapshot forKey:HistoryKey];[d synchronize];}
    }});
}
static void SaveHistory(void){
    if(HistoryPending)return;HistoryPending=YES;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.30*NSEC_PER_SEC)),dispatch_get_main_queue(),^{FlushHistory();});
}
static NSString *SheetScope(NSDictionary *sheet){return Str(sheet[@"syncID"]);}
static NSDictionary *EditSnapshot(NSDictionary *sheet){
    NSMutableDictionary *d=[NSMutableDictionary dictionary];for(NSString *key in @[@"name",@"showYear",@"showType",@"positionType",@"quantity",@"cues",@"sceneNames"])if(sheet[key])d[key]=sheet[key];
    d[@"scenePlan"]=ScenePlan(sheet);d[@"actCount"]=@(ActCount(sheet));d[@"liveSync"]=@([sheet[@"liveSync"] boolValue]);d[@"crew"]=sheet[@"crew"]?:@{};return HistoryCopy(d);
}
static void PushHistory(NSString *scope,NSDictionary *entry){
    if(!scope.length||!entry)return;NSMutableArray *undo=HistoryStack(scope,NO);[undo addObject:CopyTree(entry,NO)];while(undo.count>HistoryLimit)[undo removeObjectAtIndex:0];[HistoryStack(scope,YES) removeAllObjects];SaveHistory();
}
static void RecordEdit(NSMutableDictionary *sheet,NSDictionary *before,NSString *title){
    NSDictionary *after=EditSnapshot(sheet);if(before&&![before[@"cues"] isEqual:after[@"cues"]]){[sheet removeObjectForKey:@"actBreak"];InvalidateProgressEpoch(sheet);}if(!before||!after||[before isEqual:after])return;
    PushHistory(SheetScope(sheet),@{@"before":before,@"after":after,@"title":title,@"time":@([[NSDate date] timeIntervalSince1970])});SaveProgress(sheet);
}
static void ClearSheetHistory(NSDictionary *sheet){NSString *scope=SheetScope(sheet);if(scope.length){[HistoryState() removeObjectForKey:scope];SaveHistory();}}
static NSString *HistoryTitle(NSString *scope,BOOL redo){return Str([HistoryStack(scope,redo) lastObject][@"title"]);}
static BOOL CanHistory(NSString *scope,BOOL redo){return HistoryStack(scope,redo).count>0;}
static BOOL RestoreEdit(NSMutableDictionary *sheet,BOOL redo){
    NSString *scope=SheetScope(sheet);NSMutableArray *from=HistoryStack(scope,redo);NSDictionary *entry=from.lastObject;if(!entry)return NO;
    NSDictionary *expected=entry[redo?@"before":@"after"],*target=entry[redo?@"after":@"before"];
    if(![EditSnapshot(sheet) isEqual:EditSnapshot(expected)]){ClearSheetHistory(sheet);return NO;}
    NSArray *old=sheet[@"cues"],*next=target[@"cues"];NSInteger p=MAX(0,MIN([sheet[@"position"] integerValue],(NSInteger)old.count)),resume=p;
    if(![old isEqual:next]){
        if(entry[@"moveFrom"]&&entry[@"moveTo"]&&old.count==next.count&&p<(NSInteger)old.count){
            NSInteger from=[entry[redo?@"moveFrom":@"moveTo"] integerValue],to=[entry[redo?@"moveTo":@"moveFrom"] integerValue];
            if(p==from)resume=to;else if(from<to&&p>from&&p<=to)resume=p-1;else if(to<from&&p>=to&&p<from)resume=p+1;
        }
        else if(p==(NSInteger)old.count&&old.count)resume=next.count;
        else if(p<(NSInteger)old.count){
            id current=old[p];NSInteger found=-1,matches=0;for(NSInteger i=0;i<(NSInteger)next.count;i++)if([next[i] isEqual:current]){found=i;matches++;}
            resume=matches==1?found:MIN(p,(NSInteger)next.count);
        }
    }
    NSDictionary *copy=HistoryCopy(target);for(NSString *key in @[@"name",@"showYear",@"showType",@"positionType",@"quantity",@"cues",@"sceneNames",@"scenePlan",@"actCount",@"liveSync",@"crew"]){if(copy[key])sheet[key]=copy[key];else [sheet removeObjectForKey:key];}
    sheet[@"scenePlan"]=ScenePlan(sheet);sheet[@"actCount"]=@(ActCount(sheet));if(![old isEqual:next]){[sheet removeObjectForKey:@"actBreak"];InvalidateProgressEpoch(sheet);}sheet[@"position"]=@(MAX(0,MIN(resume,(NSInteger)[sheet[@"cues"] count])));sheet[@"mySpot"]=@(SelectedPosition(sheet));
    [HistoryStack(scope,!redo) addObject:entry];[from removeLastObject];SaveProgress(sheet);[[CSStore shared] save];SaveHistory();return YES;
}
static void RecordMembership(NSDictionary *sheet,NSUInteger index,BOOL added,NSString *title){
    NSDictionary *copy=HistoryCopy(sheet);if(!copy)return;
    PushHistory(LibraryHistory,@{@"sheet":copy,@"index":@(index),@"added":@(added),@"title":title,@"time":@([[NSDate date] timeIntervalSince1970])});
}
static NSMutableDictionary *HistoryLocal(NSString *identifier){for(NSMutableDictionary *sheet in [CSStore shared].sheets)if([SheetScope(sheet) isEqual:identifier])return sheet;return nil;}
static BOOL MembershipRemoves(NSDictionary *entry,BOOL redo){return [entry[@"added"] boolValue]!=redo;}
static BOOL RestoreMembership(BOOL redo){
    NSMutableArray *from=HistoryStack(LibraryHistory,redo);NSDictionary *entry=from.lastObject;if(!entry)return NO;
    NSMutableArray *sheets=[CSStore shared].sheets;NSString *identifier=SheetScope(entry[@"sheet"]);NSMutableDictionary *existing=HistoryLocal(identifier);NSMutableDictionary *reverse=[entry mutableCopy];
    if(MembershipRemoves(entry,redo)){
        if(!existing)return NO;reverse[@"sheet"]=HistoryCopy(existing);reverse[@"index"]=@([sheets indexOfObjectIdenticalTo:existing]);[sheets removeObjectIdenticalTo:existing];
    }else{
        if(existing)return NO;NSMutableDictionary *restored=HistoryCopy(entry[@"sheet"]);if(!restored)return NO;InvalidateProgressEpoch(restored);restored[@"scenePlan"]=ScenePlan(restored);restored[@"actCount"]=@(ActCount(restored));[sheets insertObject:restored atIndex:MIN([entry[@"index"] unsignedIntegerValue],sheets.count)];
    }
    [HistoryStack(LibraryHistory,!redo) addObject:reverse];[from removeLastObject];[[CSStore shared] save];SaveHistory();return YES;
}

static void Confirm(UIViewController *vc, NSString *heading, NSString *message, void (^done)(void)) {
    UIAlertController *a=[UIAlertController alertControllerWithTitle:heading message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Confirm" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){done();}]];
    [vc presentViewController:a animated:YES completion:nil];
}

static NSString *CreatedLabel(NSDictionary *sheet){
    NSDate *date=sheet[@"createdAt"];if(![date isKindOfClass:[NSDate class]])return @"Unknown creation date";
    NSDateFormatter *f=[NSDateFormatter new];f.dateStyle=NSDateFormatterMediumStyle;f.timeStyle=NSDateFormatterNoStyle;return [f stringFromDate:date];
}
static NSString *ShowMetadata(NSDictionary *sheet){
    NSMutableArray *parts=[NSMutableArray array];NSString *year=Str(sheet[@"showYear"]),*type=Str(sheet[@"showType"]);
    if(year.length)[parts addObject:year];if(type.length)[parts addObject:type];[parts addObject:CreatedLabel(sheet)];return [parts componentsJoinedByString:@" · "];
}

@interface CSScenePicker : CSThemedTable <UISearchBarDelegate>
@property(nonatomic,strong) NSDictionary *sheet;
@property(nonatomic,strong) NSArray *rows;
@property(nonatomic,copy) void (^chosen)(NSDictionary *);
@property(nonatomic,strong) UISearchBar *search;
@end
@implementation CSScenePicker
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"Choose scene";self.tableView.rowHeight=CSRowHeight;self.search=[UISearchBar new];self.search.placeholder=@"Search acts, scenes or names";self.search.delegate=self;ThemeSearch(self.search);self.search.frame=CGRectMake(0,0,self.view.bounds.size.width,CSFieldHeight);self.tableView.tableHeaderView=self.search;[self filter:@""];
}
- (void)filter:(NSString *)text{NSMutableArray *rows=[NSMutableArray array];for(NSDictionary *section in ScenePlan(self.sheet))if(!text.length||[NamedSection(self.sheet,section) rangeOfString:text options:NSCaseInsensitiveSearch].location!=NSNotFound)[rows addObject:section];self.rows=rows;[self.tableView reloadData];}
- (void)searchBar:(UISearchBar *)bar textDidChange:(NSString *)text{[self filter:text];}
- (void)searchBarSearchButtonClicked:(UISearchBar *)bar{[bar resignFirstResponder];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.rows.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{
    UITableViewCell *c=[t dequeueReusableCellWithIdentifier:@"sceneChoice"];if(!c)c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"sceneChoice"];
    NSDictionary *section=self.rows[p.row];c.textLabel.text=NamedSection(self.sheet,section);c.textLabel.adjustsFontSizeToFitWidth=YES;c.detailTextLabel.text=@"Select scene";c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{if(p.row>=self.rows.count)return;NSDictionary *section=self.rows[p.row];[self.search resignFirstResponder];if(self.chosen)self.chosen(section);[self.navigationController popViewControllerAnimated:YES];}
@end

@interface CSSceneManager : CSThemedTable
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,assign) NSInteger actNumber;
@property(nonatomic,strong) NSArray *rows;
@end
@implementation CSSceneManager
- (void)viewDidLoad{
    [super viewDidLoad];self.title=self.actNumber?[NSString stringWithFormat:@"Act %ld · Scenes",(long)self.actNumber]:@"Acts & scenes";self.tableView.rowHeight=CSRowHeight;
    if(self.actNumber)self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Add scene" style:UIBarButtonItemStylePlain target:self action:@selector(addScene)];
}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self reloadScenes];}
- (void)reloadScenes{if(self.actNumber)self.rows=ScenesForAct(self.sheet,self.actNumber);else{NSMutableArray *acts=[NSMutableArray array];for(NSInteger n=1;n<=ActCount(self.sheet);n++)[acts addObject:@{@"act":@(n)}];self.rows=acts;}[self.tableView reloadData];UILabel *empty=[UILabel new];empty.text=@"No scenes in this act yet.\nTap Add scene to begin.";empty.textColor=Muted();empty.textAlignment=NSTextAlignmentCenter;empty.numberOfLines=0;self.tableView.backgroundView=self.rows.count?nil:empty;}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.rows.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{
    UITableViewCell *c=[t dequeueReusableCellWithIdentifier:@"plannedScene"];if(!c)c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"plannedScene"];NSDictionary *section=self.rows[p.row];if(!self.actNumber){NSUInteger count=ScenesForAct(self.sheet,Act(section)).count;c.textLabel.text=[NSString stringWithFormat:@"Act %ld",(long)Act(section)];c.detailTextLabel.text=[NSString stringWithFormat:@"%lu scene%@ · Tap to plan",(unsigned long)count,count==1?@"":@"s"];}else{NSString *name=SceneLabel(self.sheet,section);c.textLabel.text=[NSString stringWithFormat:@"Scene %@%@",SceneNumber(section),name.length?[@" · " stringByAppendingString:name]:@""];NSUInteger count=SceneCueCount(self.sheet,section);c.detailTextLabel.text=[NSString stringWithFormat:@"%lu cue%@ · Tap to edit",(unsigned long)count,count==1?@"":@"s"];}c.textLabel.adjustsFontSizeToFitWidth=YES;c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;
}
- (void)addScene{if(self.actNumber>0&&self.actNumber<=ActCount(self.sheet))[self editScene:nil];}
- (void)editScene:(NSDictionary *)section{
    BOOL exists=section!=nil,occupied=exists&&SceneCueCount(self.sheet,section)>0;
    UIAlertController *a=[UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"%@ · Act %ld",exists?@"Edit scene":@"Add scene",(long)self.actNumber] message:occupied?@"This scene contains cues. You can edit its name; move the cues before changing its number.":@"Use a scene number like 7, 7A or 7B. The scene can be empty." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Scene number (e.g. 7A)";f.text=exists?SceneNumber(section):@"";f.autocapitalizationType=UITextAutocapitalizationTypeAllCharacters;f.autocorrectionType=UITextAutocorrectionTypeNo;f.enabled=!occupied;}];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Scene name (optional)";f.text=exists?SceneLabel(self.sheet,section):@"";}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    if(exists&&!occupied)[a addAction:[UIAlertAction actionWithTitle:@"Remove scene" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action){
        NSDictionary *before=EditSnapshot(self.sheet);NSMutableArray *plan=[ScenePlan(self.sheet) mutableCopy];[plan removeObject:section];NSMutableDictionary *names=[self.sheet[@"sceneNames"] mutableCopy]?:[NSMutableDictionary dictionary];[names removeObjectForKey:SceneKey(section)];self.sheet[@"sceneNames"]=names;self.sheet[@"scenePlan"]=plan;RecordEdit(self.sheet,before,@"Remove empty scene");[[CSStore shared] save];[self reloadScenes];
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){
        NSString *name=Clean(a.textFields[1].text);NSInteger act=self.actNumber;id scene=ParseScene(a.textFields[0].text);
        if(act<1||act>ActCount(self.sheet)||!scene||name.length>512){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Alert(self,@"Check scene",@"Scene must be 1–16 letters or numbers (numeric-only: 1–999); name up to 512 characters.");});return;}
        NSDictionary *dest=@{@"act":@(act),@"scene":scene};NSMutableArray *plan=[ScenePlan(self.sheet) mutableCopy];
        if((!exists||!SameSection(section,dest))&&[plan containsObject:dest]){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Alert(self,@"Scene already exists",@"Choose a unique scene number within this act.");});return;}
        if(!exists&&plan.count>=5000){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{Alert(self,@"Scene limit reached",@"Remove an empty scene before adding another.");});return;}
        NSDictionary *before=EditSnapshot(self.sheet);NSMutableDictionary *names=[self.sheet[@"sceneNames"] mutableCopy]?:[NSMutableDictionary dictionary];if(exists){[plan removeObject:section];[names removeObjectForKey:SceneKey(section)];}
        [plan addObject:dest];if(name.length)names[SceneKey(dest)]=name;self.sheet[@"sceneNames"]=names;self.sheet[@"scenePlan"]=plan;self.sheet[@"scenePlan"]=ScenePlan(self.sheet);RecordEdit(self.sheet,before,exists?@"Edit scene":@"Add scene");[[CSStore shared] save];[self reloadScenes];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{[t deselectRowAtIndexPath:p animated:YES];if(p.row>=self.rows.count)return;NSDictionary *row=self.rows[p.row];if(self.actNumber){[self editScene:row];return;}CSSceneManager *v=[[CSSceneManager alloc] initWithStyle:UITableViewStylePlain];v.sheet=self.sheet;v.actNumber=Act(row);[self.navigationController pushViewController:v animated:YES];}
@end

// Full-screen forms use the same layout and theme as the rest of the iPad app.
// Edits stay in the show-settings draft until the user saves the show.
@interface CSCrewForm : UIViewController <UITextFieldDelegate>
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) NSMutableArray *rows;
@property(nonatomic,strong) NSMutableDictionary *heights;
- (void)append:(UIView *)view height:(CGFloat)height;
- (void)removeRow:(UIView *)view;
- (UILabel *)label:(NSString *)title large:(BOOL)large;
- (UITextField *)field:(NSString *)value placeholder:(NSString *)placeholder;
- (UIButton *)button:(NSString *)title action:(SEL)action primary:(BOOL)primary;
- (void)focus:(UITextField *)field;
@end
@implementation CSCrewForm
- (void)viewDidLoad {
    [super viewDidLoad];self.view.backgroundColor=Canvas();ApplyChrome(self.navigationController);
    self.scroll=[[UIScrollView alloc] initWithFrame:self.view.bounds];self.scroll.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.scroll.alwaysBounceVertical=YES;self.scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;[self.view addSubview:self.scroll];
    self.rows=[NSMutableArray array];self.heights=[NSMutableDictionary dictionary];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
}
- (void)dealloc{[[NSNotificationCenter defaultCenter] removeObserver:self];}
- (NSValue *)rowKey:(UIView *)view{return [NSValue valueWithNonretainedObject:view];}
- (void)append:(UIView *)view height:(CGFloat)height{[self.rows addObject:view];self.heights[[self rowKey:view]]=@(height);[self.scroll addSubview:view];[self.view setNeedsLayout];}
- (void)removeRow:(UIView *)view{[self.heights removeObjectForKey:[self rowKey:view]];[self.rows removeObjectIdenticalTo:view];[view removeFromSuperview];[self.view setNeedsLayout];}
- (UILabel *)label:(NSString *)title large:(BOOL)large{UILabel *l=[UILabel new];l.text=title;l.numberOfLines=0;l.font=large?[UIFont boldSystemFontOfSize:26]:[UIFont systemFontOfSize:15];l.textColor=large?Ink():Muted();return l;}
- (UITextField *)field:(NSString *)value placeholder:(NSString *)placeholder{UITextField *f=[UITextField new];f.text=value;f.placeholder=placeholder;f.font=[UIFont systemFontOfSize:19];f.borderStyle=UITextBorderStyleRoundedRect;f.delegate=self;f.returnKeyType=UIReturnKeyDone;ThemeField(f);[f addTarget:self action:@selector(focus:) forControlEvents:UIControlEventEditingDidBegin];return f;}
- (UIButton *)button:(NSString *)title action:(SEL)action primary:(BOOL)primary{UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];ThemeButton(b,primary);[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];return b;}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat width=CSFormContentWidth(self.scroll.bounds.size.width),x=(self.scroll.bounds.size.width-width)/2,y=CSPad;
    for(UIView *row in self.rows){CGFloat h=[self.heights[[self rowKey:row]] doubleValue];if(h<=0)h=MAX(22,ceil([row sizeThatFits:CGSizeMake(width,CGFLOAT_MAX)].height));row.frame=CGRectMake(x,y,width,h);y+=h+CSGap;}
    self.scroll.contentSize=CGSizeMake(self.scroll.bounds.size.width,y+CSPad-CSGap);
}
- (void)focus:(UITextField *)field{CGRect r=[field convertRect:field.bounds toView:self.scroll];[self.scroll scrollRectToVisible:CGRectInset(r,0,-12) animated:YES];}
- (void)keyboard:(NSNotification *)n{if(self.navigationController.topViewController!=self)return;CGRect r=[self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];UIEdgeInsets inset=self.scroll.contentInset;inset.bottom=MAX(0,CGRectGetMaxY(self.view.bounds)-CGRectGetMinY(r));self.scroll.contentInset=inset;self.scroll.scrollIndicatorInsets=inset;for(UIView *row in self.rows){if([row isKindOfClass:[UITextField class]]&&row.isFirstResponder)[self focus:(UITextField *)row];for(UIView *child in row.subviews)if([child isKindOfClass:[UITextField class]]&&child.isFirstResponder)[self focus:(UITextField *)child];}}
- (BOOL)textFieldShouldReturn:(UITextField *)f{[f resignFirstResponder];return NO;}
@end

@interface CSCrewChoiceRow : UIView
@property(nonatomic,strong) UITextField *field;
@property(nonatomic,strong) UIButton *remove,*defaultButton;
@end
@implementation CSCrewChoiceRow
- (void)layoutSubviews{[super layoutSubviews];CGFloat w=self.bounds.size.width,h=self.bounds.size.height;CGFloat button=MAX(44,MIN(88,w*.25)),def=MAX(72,MIN(116,w*.30));self.field.frame=CGRectMake(0,0,MAX(1,w-button-def-2*CSGap),h);self.defaultButton.frame=CGRectMake(w-button-def-CSGap,0,def,h);self.remove.frame=CGRectMake(w-button,0,button,h);}
@end

@interface CSCrewVariableEditor : CSCrewForm
@property(nonatomic,strong) NSString *originalName;
@property(nonatomic,strong) NSArray *originalChoices;
@property(nonatomic,strong) NSArray *reservedNames;
@property(nonatomic,copy) void (^saved)(NSString *,NSArray *,NSString *);
@property(nonatomic,strong) NSString *originalDefault;
@property(nonatomic,weak) CSCrewChoiceRow *defaultRow;
@property(nonatomic,strong) UIButton *clearDefaultButton;
@property(nonatomic,strong) UITextField *nameField;
@property(nonatomic,strong) NSMutableArray *choices;
@property(nonatomic,strong) UIButton *addButton;
@end
@implementation CSCrewVariableEditor
- (void)viewDidLoad{
    [super viewDidLoad];self.title=self.originalName.length?@"Edit variable":@"New variable";self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Save" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    [self append:[self label:@"Variable details" large:YES] height:0];[self append:[self label:@"VARIABLE NAME" large:NO] height:0];self.nameField=[self field:self.originalName?:@"" placeholder:@"e.g. Shot size"];[self append:self.nameField height:CSFieldHeight];[self append:[self label:@"AVAILABLE CHOICES" large:NO] height:0];[self append:[self label:@"Add a separate choice for each value. Tap Default beside a choice to preselect it in new cues, or choose No default." large:NO] height:0];
    self.choices=[NSMutableArray array];for(NSString *choice in self.originalChoices){CSCrewChoiceRow *row=[self insertChoice:choice];if([choice isEqual:self.originalDefault])self.defaultRow=row;}if(!self.choices.count)[self insertChoice:@""];
    self.addButton=[self button:@"+ Add choice" action:@selector(addChoice) primary:NO];[self append:self.addButton height:CSFieldHeight];self.addButton.enabled=self.choices.count<20;self.clearDefaultButton=[self button:@"No default" action:@selector(clearDefault) primary:NO];[self append:self.clearDefaultButton height:CSFieldHeight];[self refreshDefaults];
    if(self.originalName.length){UIButton *remove=[self button:@"Remove variable" action:@selector(removeVariable) primary:NO];[remove setTitleColor:RGB(0xBC3041) forState:UIControlStateNormal];[self append:remove height:CSFieldHeight];}
    [self append:[self label:@"Saved cue values are retained if a choice or variable is removed from the configuration." large:NO] height:0];
}
- (CSCrewChoiceRow *)insertChoice:(NSString *)value{
    CSCrewChoiceRow *row=[CSCrewChoiceRow new];row.field=[self field:value placeholder:@"Enter choice"];row.remove=[self button:@"Remove" action:@selector(removeChoice:) primary:NO];[row.remove setTitleColor:RGB(0xBC3041) forState:UIControlStateNormal];row.remove.accessibilityLabel=@"Remove choice";row.defaultButton=[self button:@"Default" action:@selector(selectDefault:) primary:NO];[row addSubview:row.field];[row addSubview:row.defaultButton];[row addSubview:row.remove];[self.choices addObject:row];[self append:row height:CSFieldHeight];if(self.addButton){[self.rows removeObjectIdenticalTo:row];NSUInteger at=[self.rows indexOfObjectIdenticalTo:self.addButton];[self.rows insertObject:row atIndex:at];}return row;
}
- (void)refreshDefaults{for(CSCrewChoiceRow *row in self.choices){BOOL selected=row==self.defaultRow;ThemeButton(row.defaultButton,selected);[row.defaultButton setTitle:selected?@"✓ Default":@"Default" forState:UIControlStateNormal];row.defaultButton.accessibilityTraits=UIAccessibilityTraitButton|(selected?UIAccessibilityTraitSelected:0);}ThemeButton(self.clearDefaultButton,self.defaultRow==nil);[self.clearDefaultButton setTitle:self.defaultRow?@"No default":@"✓ No default" forState:UIControlStateNormal];}
- (void)selectDefault:(UIButton *)sender{self.defaultRow=(CSCrewChoiceRow *)sender.superview;[self refreshDefaults];}
- (void)clearDefault{self.defaultRow=nil;[self refreshDefaults];}
- (void)addChoice{if(self.choices.count>=20)return;CSCrewChoiceRow *row=[self insertChoice:@""];self.addButton.enabled=self.choices.count<20;[self refreshDefaults];[self.view layoutIfNeeded];[row.field becomeFirstResponder];[self focus:row.field];}
- (void)removeChoice:(UIButton *)sender{CSCrewChoiceRow *row=(CSCrewChoiceRow *)sender.superview;if(![self.choices containsObject:row])return;[row.field resignFirstResponder];if(self.defaultRow==row)self.defaultRow=nil;[self.choices removeObjectIdenticalTo:row];[self removeRow:row];self.addButton.enabled=YES;[self refreshDefaults];}
- (BOOL)validText:(NSString *)value limit:(NSUInteger)limit{return value.length&&value.length<=limit&&[value rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@";,="]].location==NSNotFound;}
- (void)save{
    [self.view endEditing:YES];NSString *name=Clean(self.nameField.text);
    if(![self validText:name limit:64]||([self.reservedNames containsObject:name]&&![name isEqual:self.originalName])){Alert(self,@"Check variable name",@"Use a unique name (up to 64 characters), without commas, semicolons or equals signs.");return;}
    NSMutableArray *values=[NSMutableArray array];for(CSCrewChoiceRow *row in self.choices){NSString *v=Clean(row.field.text);if(![self validText:v limit:128]||[values containsObject:v]){Alert(self,@"Check choices",@"Every choice must be non-empty and unique, up to 128 characters, without commas, semicolons or equals signs.");return;}[values addObject:v];}
    if(!values.count||values.count>20){Alert(self,@"Add a choice",@"A variable needs between 1 and 20 choices.");return;}
    NSString *defaultValue=self.defaultRow?Clean(self.defaultRow.field.text):nil;if(self.saved)self.saved(name,[values copy],defaultValue);[self.navigationController popViewControllerAnimated:YES];
}
- (void)removeVariable{UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Remove variable?" message:@"The variable will no longer be offered in new cue edits. Existing saved cue values will be retained." preferredStyle:UIAlertControllerStyleAlert];[a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];[a addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x){if(self.saved)self.saved(nil,nil,nil);[self.navigationController popViewControllerAnimated:YES];}]];[self presentViewController:a animated:YES completion:nil];}
@end

@interface CSCrewEditor : CSCrewForm
@property(nonatomic,strong) NSMutableDictionary *draft;
@property(nonatomic,strong) NSString *slotKey;
@property(nonatomic,strong) NSString *initialName,*initialPerson;
@property(nonatomic,strong) NSDictionary *initialFields,*initialDefaults;
@property(nonatomic,strong) UITextField *roleField,*personField;
@property(nonatomic,strong) NSMutableDictionary *definitions,*defaultValues;
@property(nonatomic,strong) NSMutableArray *variableRows;
@property(nonatomic,strong) NSArray *variableNames;
@end
@implementation CSCrewEditor
- (void)viewDidLoad{
    [super viewDidLoad];self.title=[NSString stringWithFormat:@"Position %@",self.slotKey];self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Save" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    self.definitions=CopyTree(self.initialFields?:@{},YES);self.defaultValues=CopyTree(self.initialDefaults?:@{},YES);self.variableRows=[NSMutableArray array];
    [self append:[self label:@"Crew member details" large:YES] height:0];[self append:[self label:@"ROLE / POSITION NAME" large:NO] height:0];self.roleField=[self field:self.initialName placeholder:@"e.g. Follow Spot 1 or Flys"];[self append:self.roleField height:CSFieldHeight];[self append:[self label:@"ASSIGNED PERSON (OPTIONAL)" large:NO] height:0];self.personField=[self field:self.initialPerson placeholder:@"Enter crew member's name"];[self append:self.personField height:CSFieldHeight];[self append:[self label:@"Cue variables" large:YES] height:0];[self append:[self label:@"Configure the options available to this position when assigning a cue." large:NO] height:0];[self rebuildVariables];
}
- (void)addVariableRow:(UIView *)row height:(CGFloat)height{[self.variableRows addObject:row];[self append:row height:height];}
- (void)rebuildVariables{
    for(UIView *row in [self.variableRows copy])[self removeRow:row];[self.variableRows removeAllObjects];self.variableNames=[[self.definitions allKeys] sortedArrayUsingSelector:@selector(compare:)];
    if(!self.variableNames.count)[self addVariableRow:[self label:@"No variables configured yet." large:NO] height:0];
    for(NSUInteger i=0;i<self.variableNames.count;i++){NSString *key=self.variableNames[i];UIButton *button=[self button:[key stringByAppendingString:@"  ›"] action:@selector(editVariable:) primary:NO];button.tag=i;button.contentHorizontalAlignment=UIControlContentHorizontalAlignmentLeft;[self addVariableRow:button height:CSFieldHeight];NSString *choices=[self.definitions[key] componentsJoinedByString:@" · "];NSString *detail=[NSString stringWithFormat:@"%@\nDefault: %@",choices,self.defaultValues[key]?:@"Not specified"];[self addVariableRow:[self label:detail large:NO] height:0];}
    UIButton *add=[self button:@"+ Add variable" action:@selector(addVariable) primary:NO];add.enabled=self.definitions.count<8;[self addVariableRow:add height:CSFieldHeight];[self addVariableRow:[self button:@"Add follow spot preset" action:@selector(preset) primary:NO] height:CSFieldHeight];[self addVariableRow:[self label:@"The preset adds missing Edge and Shot size variables without replacing your custom choices. Tap Save here, then Save in Show settings to apply your changes." large:NO] height:0];
}
- (void)openVariable:(NSString *)key{
    [self.view endEditing:YES];if(!key&&self.definitions.count>=8)return;CSCrewVariableEditor *v=[CSCrewVariableEditor new];v.originalName=key;v.originalChoices=key?self.definitions[key]:@[];v.originalDefault=key?self.defaultValues[key]:nil;v.reservedNames=self.variableNames;__weak CSCrewEditor *weakSelf=self;
    v.saved=^(NSString *name,NSArray *choices,NSString *defaultValue){CSCrewEditor *editor=weakSelf;if(!editor)return;if(key){[editor.definitions removeObjectForKey:key];[editor.defaultValues removeObjectForKey:key];}if(name){editor.definitions[name]=choices;if(defaultValue&&[choices containsObject:defaultValue])editor.defaultValues[name]=defaultValue;}[editor rebuildVariables];};[self.navigationController pushViewController:v animated:YES];
}
- (void)editVariable:(UIButton *)sender{if(sender.tag>=0&&sender.tag<(NSInteger)self.variableNames.count)[self openVariable:self.variableNames[sender.tag]];}
- (void)addVariable{[self openVariable:nil];}
- (void)preset{[self.view endEditing:YES];NSDictionary *preset=@{@"Edge":@[@"Soft",@"Hard"],@"Shot size":@[@"Full body",@"Three-quarter",@"Waist up",@"Shoulders",@"Headshot"]};NSUInteger missing=0;for(NSString *key in preset)if(!self.definitions[key])missing++;if(self.definitions.count+missing>8){Alert(self,@"Variable limit",@"There is room for up to eight variables per crew position. Remove an unused variable first.");return;}for(NSString *key in preset)if(!self.definitions[key])self.definitions[key]=preset[key];[self rebuildVariables];}
- (void)save{[self.view endEditing:YES];NSString *name=Clean(self.roleField.text),*person=Clean(self.personField.text);if(!name.length||name.length>128||person.length>128){Alert(self,@"Check crew details",@"Enter a role name and optional person, each up to 128 characters.");return;}NSMutableDictionary *slot=[@{@"name":name,@"person":person,@"fields":CopyTree(self.definitions,YES)} mutableCopy];if(self.defaultValues.count)slot[@"defaults"]=CopyTree(self.defaultValues,YES);self.draft[self.slotKey]=slot;[self.navigationController popViewControllerAnimated:YES];}
@end

@interface CSCrewManager : CSThemedTable
@property(nonatomic,strong) NSMutableDictionary *draft;
@property(nonatomic,strong) NSString *type;
@property(nonatomic,assign) NSInteger count;
@end
@implementation CSCrewManager
- (void)viewDidLoad{[super viewDidLoad];self.title=@"Crew positions";self.tableView.rowHeight=CSRowHeight;}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.tableView reloadData];}
- (NSDictionary *)model{return @{@"positionType":self.type?:@"Crew",@"quantity":@(self.count),@"crew":self.draft};}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{UITableViewCell *c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];NSInteger i=p.row+1;NSDictionary *model=[self model];c.textLabel.text=PositionDisplay(model,i);c.detailTextLabel.text=[NSString stringWithFormat:@"Position %ld · %lu variables · Tap to configure",(long)i,(unsigned long)PositionFields(model,i).count];c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{
    [t deselectRowAtIndexPath:p animated:YES];NSInteger i=p.row+1;NSDictionary *model=[self model];CSCrewEditor *editor=[CSCrewEditor new];editor.draft=self.draft;editor.slotKey=PositionKey(i);editor.initialName=PositionName(model,i);editor.initialPerson=PositionPerson(model,i);editor.initialFields=PositionFields(model,i);editor.initialDefaults=PositionDefaults(model,i);[self.navigationController pushViewController:editor animated:YES];
}
@end

@interface CSSetup : UIViewController <UITextFieldDelegate>
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,assign) BOOL creating;
@property(nonatomic,copy) void (^done)(void);
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) NSMutableArray *fields;
@property(nonatomic,strong) NSMutableArray *labels;
@property(nonatomic,strong) UILabel *heading;
@property(nonatomic,strong) UILabel *hint;
@property(nonatomic,strong) UILabel *preview;
@property(nonatomic,strong) UIButton *scenesButton;
@property(nonatomic,strong) UIButton *crewButton;
@property(nonatomic,strong) NSMutableDictionary *crewDraft;
@property(nonatomic,strong) UISwitch *liveSwitch;
@end
@implementation CSSetup
- (void)add:(NSString *)title value:(NSString *)value placeholder:(NSString *)placeholder numeric:(BOOL)numeric {
    UILabel *l=[UILabel new];l.text=title;l.font=[UIFont boldSystemFontOfSize:14];l.textColor=Muted();[self.scroll addSubview:l];[self.labels addObject:l];
    UITextField *f=[UITextField new];f.borderStyle=UITextBorderStyleRoundedRect;f.font=[UIFont systemFontOfSize:19];f.placeholder=placeholder;f.text=value;f.delegate=self;f.keyboardType=numeric?UIKeyboardTypeNumberPad:UIKeyboardTypeDefault;f.returnKeyType=UIReturnKeyDone;ThemeField(f);
    [f addTarget:self action:@selector(changed) forControlEvents:UIControlEventEditingChanged];[f addTarget:self action:@selector(focus:) forControlEvents:UIControlEventEditingDidBegin];[self.scroll addSubview:f];[self.fields addObject:f];
}
- (void)viewDidLoad{
    [super viewDidLoad];self.title=self.creating?@"New show":@"Show settings";self.view.backgroundColor=Canvas();ApplyChrome(self.navigationController);
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:self.creating?@"Create":@"Save" style:UIBarButtonItemStyleDone target:self action:@selector(save)];
    self.scroll=[[UIScrollView alloc] initWithFrame:self.view.bounds];self.scroll.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.scroll.alwaysBounceVertical=YES;self.scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;[self.view addSubview:self.scroll];
    self.crewDraft=CopyTree(self.sheet[@"crew"]?:@{},YES);self.fields=[NSMutableArray array];self.labels=[NSMutableArray array];self.heading=[UILabel new];self.heading.text=@"Show details";self.heading.font=[UIFont boldSystemFontOfSize:30];self.heading.textColor=Ink();[self.scroll addSubview:self.heading];
    [self add:@"SHOW NAME" value:Str(self.sheet[@"name"]) placeholder:@"Enter show name" numeric:NO];
    [self add:@"SHOW YEAR (OPTIONAL)" value:Str(self.sheet[@"showYear"]) placeholder:@"e.g. 2026" numeric:YES];
    [self add:@"SHOW TYPE (OPTIONAL)" value:Str(self.sheet[@"showType"]) placeholder:@"e.g. Musical, Pantomime, Concert" numeric:NO];
    [self add:@"DEFAULT POSITION TYPE" value:self.creating?@"Follow Spot":PositionType(self.sheet) placeholder:@"e.g. Follow Spot or Crew" numeric:NO];
    [self add:@"CREW POSITIONS (TOTAL)" value:self.creating?@"2":[NSString stringWithFormat:@"%ld",(long)PositionCount(self.sheet)] placeholder:@"Enter quantity (1–24)" numeric:YES];
    [self add:@"NUMBER OF ACTS" value:[NSString stringWithFormat:@"%ld",(long)ActCount(self.sheet)] placeholder:@"e.g. 2" numeric:YES];
    UILabel *liveLabel=[UILabel new];liveLabel.text=@"LIVE SYNC THIS SHEET";liveLabel.font=[UIFont boldSystemFontOfSize:14];liveLabel.textColor=Muted();[self.scroll addSubview:liveLabel];[self.labels addObject:liveLabel];self.liveSwitch=[UISwitch new];self.liveSwitch.on=[self.sheet[@"liveSync"] boolValue];self.liveSwitch.onTintColor=ActionFill();[self.scroll addSubview:self.liveSwitch];[self.fields addObject:self.liveSwitch];
    self.hint=[UILabel new];self.hint.font=[UIFont systemFontOfSize:15];self.hint.textColor=Muted();self.hint.numberOfLines=0;self.hint.text=self.creating?@"Create the show, then tap an empty act to plan its scenes.": [@"Created: " stringByAppendingString:CreatedLabel(self.sheet)];[self.scroll addSubview:self.hint];
    self.preview=[UILabel new];self.preview.numberOfLines=0;self.preview.font=[UIFont systemFontOfSize:18];self.preview.textColor=Accent();[self.scroll addSubview:self.preview];self.crewButton=[UIButton buttonWithType:UIButtonTypeSystem];ThemeButton(self.crewButton,NO);[self.crewButton setTitle:@"Manage crew & variables  ›" forState:UIControlStateNormal];[self.crewButton addTarget:self action:@selector(manageCrew) forControlEvents:UIControlEventTouchUpInside];[self.scroll addSubview:self.crewButton];if(!self.creating){self.scenesButton=[UIButton buttonWithType:UIButtonTypeSystem];[self.scenesButton setTitle:@"Manage acts & scenes  ›" forState:UIControlStateNormal];ThemeButton(self.scenesButton,NO);[self.scenesButton addTarget:self action:@selector(manageScenes) forControlEvents:UIControlEventTouchUpInside];[self.scroll addSubview:self.scenesButton];}[self changed];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
}
- (void)manageCrew{if(![self validNumber:[self value:4] low:1 high:MaxPositions]){Alert(self,@"Set crew size",@"Enter a number of positions from 1 to 24 first.");return;}[self.view endEditing:YES];CSCrewManager *v=[[CSCrewManager alloc] initWithStyle:UITableViewStylePlain];v.draft=self.crewDraft;v.type=[self value:3];v.count=[[self value:4] integerValue];[self.navigationController pushViewController:v animated:YES];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self changed];}
- (BOOL)checkActCount{NSString *raw=[self value:5];if(![self validNumber:raw low:1 high:999]){Alert(self,@"Check number of acts",@"Enter a whole number from 1 to 999.");return NO;}if(!CSActCountAllowed((int)[raw integerValue],(int)RequiredActs(self.sheet))){Alert(self,@"Keep existing acts",[NSString stringWithFormat:@"Act %ld already contains scenes or cues. Remove or move them before reducing the number of acts.",(long)RequiredActs(self.sheet)]);return NO;}return YES;}
- (void)manageScenes{if(![self checkActCount])return;NSInteger count=[[self value:5] integerValue];if(count!=ActCount(self.sheet)){NSDictionary *before=EditSnapshot(self.sheet);self.sheet[@"actCount"]=@(count);RecordEdit(self.sheet,before,@"Change act count");[[CSStore shared] save];}[self.view endEditing:YES];CSSceneManager *v=[[CSSceneManager alloc] initWithStyle:UITableViewStylePlain];v.sheet=self.sheet;[self.navigationController pushViewController:v animated:YES];}
- (void)dealloc{[[NSNotificationCenter defaultCenter] removeObserver:self];}
- (NSString *)value:(NSUInteger)i{return Clean(((UITextField *)self.fields[i]).text);}
- (BOOL)validNumber:(NSString *)raw low:(NSInteger)lo high:(NSInteger)hi{NSInteger n=[raw integerValue];return raw.length&&n>=lo&&n<=hi&&[raw rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location==NSNotFound;}
- (void)changed{
    NSString *type=[self value:3],*quantity=[self value:4];NSMutableArray *names=[NSMutableArray array];
    if(type.length&&[self validNumber:quantity low:1 high:MaxPositions]){for(NSInteger i=1;i<=[quantity integerValue];i++)[names addObject:PositionDisplay(@{@"positionType":type,@"crew":self.crewDraft?:@{}},i)];}
    self.preview.text=names.count?[NSString stringWithFormat:@"POSITIONS\n%@",[names componentsJoinedByString:@"\n"]]:@"Enter a position type and quantity to generate your positions.";
    [self.view setNeedsLayout];
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat w=CSFormContentWidth(self.scroll.bounds.size.width),x=(self.scroll.bounds.size.width-w)/2,y=CSPad;
    self.heading.frame=CGRectMake(x,y,w,40);y+=40+CSGap;
    for(NSUInteger i=0;i<self.fields.count;i++){UILabel *l=self.labels[i];UIView *f=self.fields[i];l.frame=CGRectMake(x,y,w,22);y+=22+CSLabelGap;if(f==self.liveSwitch)f.frame=CGRectMake(x,y+(CSFieldHeight-31)/2,51,31);else f.frame=CGRectMake(x,y,w,CSFieldHeight);y+=CSFieldHeight+CSPad;}
    CGFloat h=ceil([self.hint sizeThatFits:CGSizeMake(w,CGFLOAT_MAX)].height);self.hint.frame=CGRectMake(x,y,w,h);y+=h+CSPad;
    self.crewButton.frame=CGRectMake(x,y,w,CSFieldHeight);y+=CSFieldHeight+CSPad;
    if(self.scenesButton){self.scenesButton.frame=CGRectMake(x,y,w,CSFieldHeight);y+=CSFieldHeight+CSPad;}
    h=ceil([self.preview sizeThatFits:CGSizeMake(w,CGFLOAT_MAX)].height);self.preview.frame=CGRectMake(x,y,w,h);y+=h+CSPad;self.scroll.contentSize=CGSizeMake(self.scroll.bounds.size.width,y);
}
- (void)focus:(UIView *)v{[self.scroll scrollRectToVisible:CGRectInset(v.frame,0,-12) animated:YES];}
- (void)keyboard:(NSNotification *)n{CGRect r=[self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];UIEdgeInsets inset=self.scroll.contentInset;inset.bottom=MAX(0,CGRectGetMaxY(self.view.bounds)-CGRectGetMinY(r));self.scroll.contentInset=inset;self.scroll.scrollIndicatorInsets=inset;for(UIView *v in self.fields)if(v.isFirstResponder)[self focus:v];}
- (BOOL)textFieldShouldReturn:(UITextField *)f{[f resignFirstResponder];return NO;}
- (void)save{
    NSString *name=[self value:0],*year=[self value:1],*type=[self value:2],*positionType=[self value:3],*quantity=[self value:4];
    if(!name.length||!positionType.length||![self validNumber:quantity low:1 high:MaxPositions]){Alert(self,@"Check show details",@"Enter a show name, position type and quantity from 1 to 24.");return;}
    if(year.length&&(year.length!=4||![self validNumber:year low:1000 high:9999])){Alert(self,@"Check show year",@"Use a four-digit year or leave it blank.");return;}
    if(![self checkActCount])return;
    NSDictionary *before=self.creating?nil:EditSnapshot(self.sheet);[self.view endEditing:YES];self.sheet[@"actCount"]=@([[self value:5] integerValue]);self.sheet[@"liveSync"]=@(self.liveSwitch.on);self.sheet[@"name"]=name;self.sheet[@"showYear"]=year;self.sheet[@"showType"]=type;self.sheet[@"positionType"]=positionType;self.sheet[@"quantity"]=@([quantity integerValue]);self.sheet[@"crew"]=CopyTree(self.crewDraft,YES);self.sheet[@"mySpot"]=@(self.creating?1:SelectedPosition(self.sheet));if(self.creating)self.sheet[@"createdAt"]=[NSDate date];else{RecordEdit(self.sheet,before,@"Show settings");[[CSStore shared] save];}
    void (^done)(void)=self.done;[self.navigationController popViewControllerAnimated:NO];if(done)done();
}
@end
static void ConfigureSheet(UIViewController *vc,NSMutableDictionary *sheet,BOOL creating,void (^done)(void)){
    CSSetup *setup=[CSSetup new];setup.sheet=sheet;setup.creating=creating;setup.done=done;[vc.navigationController pushViewController:setup animated:YES];
}

// A small, read-only audience-view stage map shared by cue editing and show mode.
@interface CSEntranceView : UIView
@property(nonatomic,assign) NSInteger entrance;
@end
@implementation CSEntranceView
- (instancetype)initWithFrame:(CGRect)frame{if((self=[super initWithFrame:frame])){ThemeSurface(self,Surface());self.contentMode=UIViewContentModeRedraw;self.userInteractionEnabled=NO;self.isAccessibilityElement=YES;}return self;}
- (void)setEntrance:(NSInteger)value{_entrance=MAX(0,MIN(6,value));self.accessibilityLabel=[NSString stringWithFormat:@"Entrance: %s. Viewed from the audience.",CSEntries[_entrance].label];[self setNeedsDisplay];}
- (void)drawRect:(CGRect)rect{
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;if(w<40||h<30)return;
    CGFloat mw=MIN(w-12,h*2.4),mx=(w-mw)/2;CGFloat mh=h-6,my=3;
    CGPoint (^point)(double,double)=^CGPoint(double x,double y){return CGPointMake(mx+x*mw,my+y*mh);};
    CGPoint a=point(.24,.24),b=point(.76,.70);CGRect stage=CGRectMake(a.x,a.y,b.x-a.x,b.y-a.y);
    [Raised() setFill];UIRectFill(stage);[Border() setStroke];UIBezierPath *outline=[UIBezierPath bezierPathWithRect:stage];outline.lineWidth=1.5;[outline stroke];
    void (^label)(NSString *,CGPoint,CGFloat,UIColor *)=^(NSString *t,CGPoint p,CGFloat size,UIColor *color){NSDictionary *attrs=@{NSFontAttributeName:[UIFont boldSystemFontOfSize:size],NSForegroundColorAttributeName:color};CGSize z=[t sizeWithAttributes:attrs];[t drawAtPoint:CGPointMake(p.x-z.width/2,p.y-z.height/2) withAttributes:attrs];};
    label(@"STAGE",point(.5,.45),MIN(12,h*.14),Muted());
    label(@"AUDIENCE",point(.5,.97),MIN(10,h*.095),Muted());
    if(!self.entrance){label(@"No entrance selected",point(.5,.10),MIN(13,h*.14),Muted());return;}
    CSEntry e=CSEntries[self.entrance];label([NSString stringWithUTF8String:e.label],point(.5,.10),MIN(15,h*.15),Accent());
    CGPoint from=point(e.x1,e.y1),to=point(e.x2,e.y2);
    CGFloat dx=to.x-from.x,dy=to.y-from.y,len=hypot(dx,dy);if(len<1)return;CGFloat ux=dx/len,uy=dy/len,head=MIN(11,MAX(5,h*.11));
    UIBezierPath *arrow=[UIBezierPath bezierPath];[arrow moveToPoint:from];[arrow addLineToPoint:to];[arrow moveToPoint:CGPointMake(to.x-ux*head-uy*head*.6,to.y-uy*head+ux*head*.6)];[arrow addLineToPoint:to];[arrow addLineToPoint:CGPointMake(to.x-ux*head+uy*head*.6,to.y-uy*head-ux*head*.6)];arrow.lineWidth=MAX(2,MIN(4,h*.035));arrow.lineCapStyle=kCGLineCapRound;arrow.lineJoinStyle=kCGLineJoinRound;[Accent() setStroke];[arrow stroke];
}
@end

@interface CSEditor : UIViewController <UITextFieldDelegate>
@property(nonatomic,strong) NSDictionary *cue;
@property(nonatomic,strong) NSDictionary *defaults;
@property(nonatomic,copy) void (^completion)(NSDictionary *,BOOL);
@property(nonatomic,strong) NSDictionary *selectedScene;
@property(nonatomic,strong) UIButton *sceneButton;
@property(nonatomic,strong) NSDictionary *sheet;
@property(nonatomic,strong) UITextField *triggerField;
@property(nonatomic,strong) UIButton *entranceButton;
@property(nonatomic,strong) CSEntranceView *entranceMap;
@property(nonatomic,assign) NSInteger entrance;
@property(nonatomic,strong) NSMutableArray *actionFields;
@property(nonatomic,strong) NSMutableArray *assignmentFields;
@property(nonatomic,strong) NSMutableArray *variableValues;
@property(nonatomic,strong) NSMutableDictionary *variableButtons;
@property(nonatomic,strong) NSMutableIndexSet *assignmentTouched;
@property(nonatomic,strong) NSMutableArray *noteFields;
@property(nonatomic,strong) NSMutableArray *suggestions;
@property(nonatomic,strong) NSMutableIndexSet *touched;
@property(nonatomic,assign) BOOL applyingDefaults;
@property(nonatomic,strong) UISwitch *following;
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) NSMutableArray *fields;
@property(nonatomic,strong) NSMutableArray *labels;
@end
@implementation CSEditor
- (UITextField *)field:(NSString *)placeholder value:(NSString *)value numeric:(BOOL)numeric {
    UITextField *f=[UITextField new];f.borderStyle=UITextBorderStyleRoundedRect;f.font=[UIFont systemFontOfSize:19];f.delegate=self;f.placeholder=placeholder;f.text=value;f.keyboardType=numeric?UIKeyboardTypeNumberPad:UIKeyboardTypeDefault;f.autocapitalizationType=UITextAutocapitalizationTypeSentences;ThemeField(f);[f addTarget:self action:@selector(focus:) forControlEvents:UIControlEventEditingDidBegin];return f;
}
- (UITextView *)notes:(NSString *)value {UITextView *v=[UITextView new];v.font=[UIFont systemFontOfSize:19];v.text=value;ThemeNotes(v);return v;}
- (void)addField:(UIView *)field label:(NSString *)label {UILabel *l=[UILabel new];l.text=label;l.font=[UIFont boldSystemFontOfSize:14];l.textColor=Muted();l.numberOfLines=2;[self.scroll addSubview:l];[self.scroll addSubview:field];[self.labels addObject:l];[self.fields addObject:field];}
- (void)viewDidLoad {
    [super viewDidLoad];self.title=self.cue?@"Edit cue":@"New cue";self.view.backgroundColor=Canvas();
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    self.scroll=[[UIScrollView alloc] initWithFrame:self.view.bounds];self.scroll.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;self.scroll.alwaysBounceVertical=YES;self.scroll.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;[self.view addSubview:self.scroll];self.fields=[NSMutableArray array];self.labels=[NSMutableArray array];
    NSDictionary *seed=self.cue?:self.defaults?:@{};
    self.selectedScene=@{@"act":@(Act(seed)),@"scene":Scene(seed)};
    self.sceneButton=[UIButton buttonWithType:UIButtonTypeSystem];ThemeButton(self.sceneButton,NO);self.sceneButton.titleLabel.adjustsFontSizeToFitWidth=YES;[self.sceneButton setTitle:[NamedSection(self.sheet,self.selectedScene) stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];[self.sceneButton addTarget:self action:@selector(chooseScene) forControlEvents:UIControlEventTouchUpInside];[self addField:self.sceneButton label:@"ACT / SCENE"];
    if(self.cue){self.following=[UISwitch new];[self addField:self.following label:@"MOVE THIS AND FOLLOWING CUES IN THE ORIGINAL SCENE"];}
    self.triggerField=[self field:@"e.g. On entrance" value:Str(self.cue[@"trigger"]) numeric:NO];[self addField:self.triggerField label:@"SHARED TRIGGER / STANDBY"];
    self.entrance=EntranceIndex(self.cue);self.entranceButton=[UIButton buttonWithType:UIButtonTypeSystem];ThemeButton(self.entranceButton,NO);[self.entranceButton addTarget:self action:@selector(chooseEntrance) forControlEvents:UIControlEventTouchUpInside];[self addField:self.entranceButton label:@"ENTRANCE LOCATION (OPTIONAL)"];self.entranceMap=[[CSEntranceView alloc] initWithFrame:CGRectZero];[self addField:self.entranceMap label:@"STAGE MAP · AUDIENCE VIEW"];[self updateEntrance];
    self.assignmentFields=[NSMutableArray array];self.variableValues=[NSMutableArray array];self.variableButtons=[NSMutableDictionary dictionary];self.assignmentTouched=[NSMutableIndexSet indexSet];self.actionFields=[NSMutableArray array];self.noteFields=[NSMutableArray array];self.suggestions=[NSMutableArray array];self.touched=[NSMutableIndexSet indexSet];
    for(NSInteger i=1;i<=PositionCount(self.sheet);i++){
        NSString *name=PositionDisplay(self.sheet,i);UISwitch *assigned=[UISwitch new];assigned.tag=i;assigned.on=self.cue?PositionAssigned(self.cue,i):!CrewMode(self.sheet);assigned.onTintColor=ActionFill();[assigned addTarget:self action:@selector(assignmentChanged:) forControlEvents:UIControlEventValueChanged];[self.assignmentFields addObject:assigned];[self addField:assigned label:[[name stringByAppendingString:@" · ASSIGNED TO THIS CUE"] uppercaseString]];
        NSString *action=self.cue?SpotTitle(self.cue,i):CrewMode(self.sheet)?@"":LastAction(self.sheet[@"cues"],seed,i);
        UITextField *field=[self field:@"No action recorded" value:action numeric:NO];field.tag=i;
        [field addTarget:self action:@selector(actionEdited:) forControlEvents:UIControlEventEditingChanged];[self.actionFields addObject:field];[self.suggestions addObject:action];[self addField:field label:[[name stringByAppendingString:@" action"] uppercaseString]];
        UITextView *notes=[self notes:self.cue?SpotNotes(self.cue,i):@""];[self.noteFields addObject:notes];[self addField:notes label:[[name stringByAppendingString:@" notes (optional)"] uppercaseString]];
        NSMutableDictionary *values=[(self.cue?PositionValues(self.cue,i):PositionDefaults(self.sheet,i)) mutableCopy];[self.variableValues addObject:values];NSDictionary *defs=PositionFields(self.sheet,i);for(NSString *key in [[defs allKeys] sortedArrayUsingSelector:@selector(compare:)]){UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];ThemeButton(button,NO);[button setTitle:[(Str(values[key]).length?Str(values[key]):@"Not specified") stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];[button addTarget:self action:@selector(chooseVariable:) forControlEvents:UIControlEventTouchUpInside];NSString *identifier=[NSString stringWithFormat:@"%ld/%@",(long)i,key];self.variableButtons[identifier]=button;[self addField:button label:[[NSString stringWithFormat:@"%@ · %@",name,key] uppercaseString]];}
    }

    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(textFocus:) name:UITextViewTextDidBeginEditingNotification object:nil];
}
- (void)dealloc {[[NSNotificationCenter defaultCenter] removeObserver:self];}
- (void)updateEntrance{[self.entranceButton setTitle:[[NSString stringWithUTF8String:CSEntries[self.entrance].label] stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];self.entranceMap.entrance=self.entrance;[self.view setNeedsLayout];}
- (void)chooseEntrance{
    [self.view endEditing:YES];UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Entrance location" message:@"Viewed from the auditorium. Stage left is the actor's left; house and auditorium left are the audience's left." preferredStyle:UIAlertControllerStyleActionSheet];
    for(NSInteger i=0;i<7;i++){NSString *name=[NSString stringWithUTF8String:CSEntries[i].label];if(i==self.entrance)name=[name stringByAppendingString:@" ✓"];[a addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){self.entrance=i;[self updateEntrance];}]];}
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.sourceView=self.entranceButton;a.popoverPresentationController.sourceRect=self.entranceButton.bounds;[self presentViewController:a animated:YES completion:nil];
}
- (void)assignmentChanged:(UISwitch *)sender{[self.assignmentTouched addIndex:sender.tag-1];}
- (void)chooseVariable:(UIButton *)sender{
    NSString *identifier=[[self.variableButtons allKeysForObject:sender] firstObject];NSRange slash=[identifier rangeOfString:@"/"];if(slash.location==NSNotFound)return;NSInteger i=[[identifier substringToIndex:slash.location] integerValue];if(i<1||i>(NSInteger)self.variableValues.count)return;NSString *key=[identifier substringFromIndex:slash.location+1];NSMutableDictionary *values=self.variableValues[i-1];
    [self.view endEditing:YES];UIAlertController *a=[UIAlertController alertControllerWithTitle:key message:PositionDisplay(self.sheet,i) preferredStyle:UIAlertControllerStyleActionSheet];
    NSMutableArray *choices=[NSMutableArray arrayWithObject:@""];[choices addObjectsFromArray:PositionFields(self.sheet,i)[key]?:@[]];for(NSString *value in choices){NSString *title=value.length?value:@"Not specified";[a addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){if(value.length)values[key]=value;else [values removeObjectForKey:key];[sender setTitle:[title stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];}]];}
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.sourceView=sender;a.popoverPresentationController.sourceRect=sender.bounds;[self presentViewController:a animated:YES completion:nil];
}
- (void)actionEdited:(UITextField *)field{if(!self.applyingDefaults)[self.touched addIndex:field.tag-1];}
- (void)chooseScene{
    [self.view endEditing:YES];CSScenePicker *picker=[[CSScenePicker alloc] initWithStyle:UITableViewStylePlain];picker.sheet=self.sheet;__weak CSEditor *weakSelf=self;
    picker.chosen=^(NSDictionary *section){CSEditor *v=weakSelf;v.selectedScene=section;[v.sceneButton setTitle:[NamedSection(v.sheet,section) stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];[v sectionChanged];};[self.navigationController pushViewController:picker animated:YES];
}
- (void)sectionChanged{
    if(self.cue||CrewMode(self.sheet))return;NSDictionary *dest=self.selectedScene;
    self.applyingDefaults=YES;
    for(NSUInteger i=0;i<self.actionFields.count;i++){
        NSString *suggestion=LastAction(self.sheet[@"cues"],dest,i+1);
        if(![self.touched containsIndex:i])((UITextField *)self.actionFields[i]).text=suggestion;
        self.suggestions[i]=suggestion;
    }
    self.applyingDefaults=NO;
}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat w=CSFormContentWidth(self.scroll.bounds.size.width),x=(self.scroll.bounds.size.width-w)/2,y=CSPad;
    for(NSUInteger i=0;i<self.fields.count;i++){UILabel *l=self.labels[i];UIView *v=self.fields[i];CGFloat lh=MAX(22,ceil([l sizeThatFits:CGSizeMake(w,CGFLOAT_MAX)].height));l.frame=CGRectMake(x,y,w,lh);y+=lh+CSLabelGap;
        CGFloat h=v==self.entranceMap?128:([v isKindOfClass:[UITextView class]]?2*CSFieldHeight:CSFieldHeight);if([v isKindOfClass:[UISwitch class]]){v.frame=CGRectMake(x,y+(CSFieldHeight-31)/2,51,31);}else v.frame=CGRectMake(x,y,w,h);y+=h+CSPad;
    }self.scroll.contentSize=CGSizeMake(self.scroll.bounds.size.width,y);
}
- (void)focus:(UIView *)v {[self.scroll scrollRectToVisible:CGRectInset(v.frame,0,-12) animated:YES];}
- (void)textFocus:(NSNotification *)n {if([self.fields containsObject:n.object])[self focus:n.object];}
- (void)keyboard:(NSNotification *)n {CGRect r=[self.view convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromView:nil];CGFloat overlap=MAX(0,CGRectGetMaxY(self.view.bounds)-CGRectGetMinY(r));UIEdgeInsets inset=self.scroll.contentInset;inset.bottom=overlap;self.scroll.contentInset=inset;self.scroll.scrollIndicatorInsets=inset;for(UIView *v in self.fields)if(v.isFirstResponder)[self focus:v];}
- (BOOL)textFieldShouldReturn:(UITextField *)f {[f resignFirstResponder];return NO;}
- (void)cancel {[self dismissViewControllerAnimated:YES completion:nil];}
- (void)save {
    if(!self.selectedScene||![ScenePlan(self.sheet) containsObject:self.selectedScene]){Alert(self,@"Choose a scene",@"Select an existing scene before saving.");return;}
    NSInteger act=Act(self.selectedScene);id scene=Scene(self.selectedScene);
    // Preserve hidden positions when the configured quantity is reduced.
    NSMutableDictionary *positions=self.cue?NormalizedPositions(self.cue,2):[NSMutableDictionary dictionary];
    for(NSUInteger i=0;i<self.actionFields.count;i++){
        UITextField *f=self.actionFields[i];UITextView *v=self.noteFields[i];
        NSMutableDictionary *p=[@{@"action":Clean(f.text),@"notes":Clean(v.text)} mutableCopy];if((!self.cue&&CrewMode(self.sheet))||[self.assignmentTouched containsIndex:i]||PositionExplicit(self.cue,i+1))p[@"assigned"]=@(((UISwitch *)self.assignmentFields[i]).on);NSDictionary *values=self.variableValues[i];if(values.count)p[@"values"]=values;positions[PositionKey(i+1)]=p;
    }
    NSMutableDictionary *cue=[@{@"positions":positions,@"trigger":Clean(self.triggerField.text),@"act":@(act),@"scene":scene} mutableCopy];if(self.entrance)cue[@"entrance"]=[NSString stringWithUTF8String:CSEntries[self.entrance].key];if(self.completion)self.completion(cue,self.following.isOn);
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

@interface CSJump : CSThemedTable
@property(nonatomic,strong) NSArray *cues;
@property(nonatomic,strong) NSDictionary *sheet;
@property(nonatomic,copy) void (^selected)(NSInteger);
@property(nonatomic,strong) NSMutableArray *starts;
@property(nonatomic,strong) NSData *visibleEvents;
@end
@implementation CSJump
- (void)viewDidLoad {[super viewDidLoad];self.title=@"Jump to scene";self.starts=[NSMutableArray array];if(self.visibleEvents){const int *events=self.visibleEvents.bytes;NSUInteger count=self.visibleEvents.length/sizeof(int);NSDictionary *last=nil;for(NSUInteger j=0;j<count;j++){if(CSNavIsBreak(events[j]))continue;NSInteger i=CSNavIndex(events[j]);if(i<0||i>=(NSInteger)self.cues.count)continue;NSDictionary *cue=self.cues[i];if(!last||!SameSection(last,cue)){[self.starts addObject:@(i)];last=cue;}}}else for(NSUInteger i=0;i<self.cues.count;i++)if(i==0||!SameSection(self.cues[i],self.cues[i-1]))[self.starts addObject:@(i)];self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];self.tableView.rowHeight=CSRowHeight;}
- (void)close {[self dismissViewControllerAnimated:YES completion:nil];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.starts.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{UITableViewCell *cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];NSInteger i=[self.starts[p.row] integerValue];cell.textLabel.text=NamedSection(self.sheet,self.cues[i]);cell.textLabel.adjustsFontSizeToFitWidth=YES;NSDictionary *cue=self.cues[i];NSString *summary=Str(cue[@"trigger"]);if(!summary.length)summary=self.visibleEvents?SpotTitle(cue,SelectedPosition(self.sheet)):CueSummary(cue,self.sheet);cell.detailTextLabel.text=[NSString stringWithFormat:@"Starts at Cue %ld%@",(long)i+1,summary.length?[@" · " stringByAppendingString:summary]:@""];return cell;}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{NSInteger i=[self.starts[p.row] integerValue];void (^selected)(NSInteger)=self.selected;[self dismissViewControllerAnimated:YES completion:^{if(selected)selected(i);}];}
@end


// Local annotations use exact cue content plus occurrence and operator, not a mutable cue number.
// Canonical arrays ensure that unchanged cues retain drawings after a move or a reload.
static NSString *InkCueHash(NSDictionary *cue){
    NSMutableArray *parts=[NSMutableArray arrayWithObjects:@(Act(cue)),Scene(cue),Str(cue[@"trigger"]),nil];
    NSDictionary *positions=cue[@"positions"];
    for(NSString *key in [[positions allKeys] sortedArrayUsingSelector:@selector(compare:)]){
        [parts addObject:@[key,Str(positions[key][@"action"]),Str(positions[key][@"notes"])]];
    }
    NSData *data=[NSJSONSerialization dataWithJSONObject:parts options:0 error:NULL];if(!data)return @"";
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(data.bytes,(CC_LONG)data.length,digest);
    NSMutableString *hash=[NSMutableString string];for(NSUInteger i=0;i<sizeof(digest);i++)[hash appendFormat:@"%02x",digest[i]];return hash;
}
static NSString *InkKey(NSArray *cues,NSInteger p,NSInteger spot){
    if(p<0||p>=(NSInteger)cues.count)return @"";
    NSDictionary *cue=cues[p];NSUInteger occurrence=0;for(NSInteger i=0;i<p;i++)if([cues[i] isEqual:cue])occurrence++;
    return [NSString stringWithFormat:@"%@/%lu/%ld",InkCueHash(cue),(unsigned long)occurrence,(long)spot];
}
typedef struct { uint16_t x,y; } CSInkPoint;
static const NSUInteger InkStrokeLimit=64,InkPointLimit=512,InkSheetBytes=2*1024*1024;
@interface CSInkView : UIView
@property(nonatomic,strong) NSArray *strokes;
@property(nonatomic,strong) NSMutableData *pending;
@property(nonatomic,strong) UITouch *tracked;
@property(nonatomic,assign) CGPoint startPoint;
@property(nonatomic,assign) CSInkGesture classification;
@property(nonatomic,assign) BOOL blocked;
@property(nonatomic,copy) void (^tapped)(CGPoint);
@property(nonatomic,copy) void (^finishedStroke)(NSData *);
- (void)cancelStroke;
@end
@implementation CSInkView
- (instancetype)initWithFrame:(CGRect)frame{
    if((self=[super initWithFrame:frame])){self.backgroundColor=[UIColor clearColor];self.opaque=NO;self.clipsToBounds=YES;self.multipleTouchEnabled=YES;self.exclusiveTouch=YES;self.contentMode=UIViewContentModeRedraw;self.layer.cornerRadius=CSRadius;self.isAccessibilityElement=NO;self.strokes=@[];}return self;
}
- (void)setStrokes:(NSArray *)strokes{_strokes=[strokes copy]?:@[];[self setNeedsDisplay];}
- (void)cancelStroke{self.tracked=nil;self.pending=nil;self.classification=CSInkBegin(0,0,0);[self setNeedsDisplay];}
- (void)appendPoint:(CGPoint)p{
    CGFloat w=MAX(1,self.bounds.size.width),h=MAX(1,self.bounds.size.height);
    CSInkPoint v={(uint16_t)(MAX(0,MIN(1,p.x/w))*65535),(uint16_t)(MAX(0,MIN(1,p.y/h))*65535)};
    NSUInteger n=self.pending.length/sizeof(v);
    if(n){CSInkPoint last;[self.pending getBytes:&last range:NSMakeRange((n-1)*sizeof(v),sizeof(v))];if(last.x==v.x&&last.y==v.y)return;}
    if(n>=InkPointLimit)[self.pending replaceBytesInRange:NSMakeRange((n-1)*sizeof(v),sizeof(v)) withBytes:&v];else [self.pending appendBytes:&v length:sizeof(v)];
}
- (void)updatePoint:(CGPoint)p timestamp:(NSTimeInterval)timestamp{
    CSInkGesture state=self.classification;CSInkMove(&state,p.x,p.y);self.classification=state;
    if(state.drawing){if(!self.pending){self.pending=[NSMutableData data];[self appendPoint:self.startPoint];}[self appendPoint:p];[self setNeedsDisplay];}
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event{
    if(self.blocked||self.tracked||touches.count!=1){self.blocked=YES;[self cancelStroke];return;}
    UITouch *touch=touches.anyObject;self.tracked=touch;self.startPoint=[touch locationInView:self];self.classification=CSInkBegin(self.startPoint.x,self.startPoint.y,touch.timestamp);
}
- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event{
    if(self.blocked||!self.tracked||![touches containsObject:self.tracked])return;[self updatePoint:[self.tracked locationInView:self] timestamp:self.tracked.timestamp];
}
- (void)unblockIfFinished:(UIEvent *)event{
    for(UITouch *t in [event touchesForView:self])if(t.phase!=UITouchPhaseEnded&&t.phase!=UITouchPhaseCancelled)return;self.blocked=NO;
}
- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event{
    if(!self.blocked&&self.tracked&&[touches containsObject:self.tracked]){
        UITouch *t=self.tracked;[self updatePoint:[t locationInView:self] timestamp:t.timestamp];CSInkResult result=CSInkEnd(self.classification,t.timestamp);
        NSData *stroke=[self.pending copy];CGPoint origin=self.startPoint;[self cancelStroke];
        if(result==CSInkDraw&&stroke.length>=2*sizeof(CSInkPoint)&&self.finishedStroke)self.finishedStroke(stroke);
        else if(result==CSInkTap&&self.tapped)self.tapped(origin);
    }[self unblockIfFinished:event];
}
- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event{self.blocked=YES;[self cancelStroke];[self unblockIfFinished:event];}
- (void)drawStroke:(NSData *)stroke context:(CGContextRef)c{
    if(![stroke isKindOfClass:[NSData class]]||stroke.length<2*sizeof(CSInkPoint)||stroke.length%sizeof(CSInkPoint)||stroke.length>InkPointLimit*sizeof(CSInkPoint))return;
    const CSInkPoint *points=stroke.bytes;NSUInteger n=stroke.length/sizeof(CSInkPoint);CGFloat w=self.bounds.size.width/65535.0,h=self.bounds.size.height/65535.0;
    CGContextBeginPath(c);CGContextMoveToPoint(c,points[0].x*w,points[0].y*h);for(NSUInteger i=1;i<n;i++)CGContextAddLineToPoint(c,points[i].x*w,points[i].y*h);CGContextStrokePath(c);
}
- (void)drawRect:(CGRect)rect{
    CGContextRef c=UIGraphicsGetCurrentContext();if(!c)return;
    UIColor *color=Dark()?[UIColor colorWithRed:1 green:.76 blue:.20 alpha:.94]:[UIColor colorWithRed:.68 green:.18 blue:.06 alpha:.94];
    CGContextSetStrokeColorWithColor(c,color.CGColor);CGContextSetLineWidth(c,3.5);CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
    for(NSData *stroke in self.strokes)[self drawStroke:stroke context:c];[self drawStroke:self.pending context:c];
}
@end

static BOOL ActBreakAt(NSArray *cues,NSInteger p){return p>=0&&p+1<(NSInteger)cues.count&&Act(cues[p])!=Act(cues[p+1]);}
static BOOL OnActBreak(NSDictionary *sheet){NSInteger p=[sheet[@"position"] integerValue];return [sheet[@"actBreak"] isKindOfClass:[NSNumber class]]&&[sheet[@"actBreak"] integerValue]==p&&ActBreakAt(sheet[@"cues"],p);}
static NSData *NavigationStops(NSDictionary *sheet){
    NSArray *cues=sheet[@"cues"];NSInteger selected=SelectedPosition(sheet),quantity=PositionCount(sheet);BOOL all=ShowOtherPositions(sheet);
    NSMutableArray *last=[NSMutableArray array],*notes=[NSMutableArray array];for(NSInteger i=0;i<quantity;i++){[last addObject:@""];[notes addObject:@""];}
    NSMutableData *stops=[NSMutableData data];
    for(NSInteger p=0;p<(NSInteger)cues.count;p++){
        NSDictionary *cue=cues[p];BOOL changed=NO;
        for(NSInteger i=1;i<=quantity;i++){
            NSString *action=SpotTitle(cue,i),*note=SpotNotes(cue,i);
            BOOL explicit=PositionExplicit(cue,i),assigned=PositionAssigned(cue,i);if((all||i==selected)&&CSNavRoleChange(explicit,assigned,CSNavChange(action.length>0,[action isEqual:last[i-1]],note.length>0,[note isEqual:notes[i-1]]),VariableSummary(sheet,cue,i).length>0))changed=YES;
            if(!explicit||assigned){if(action.length)last[i-1]=action;notes[i-1]=note;}
        }
        if(changed||(all&&p==0&&!PositionExplicit(cue,selected))){int event=CSNavEvent((int)p,false);[stops appendBytes:&event length:sizeof(event)];}
        if(ActBreakAt(cues,p)){int event=CSNavEvent((int)p,true);[stops appendBytes:&event length:sizeof(event)];}
    }
    int end=CSNavEvent((int)cues.count,false);[stops appendBytes:&end length:sizeof(end)];return stops;
}
@interface CSShow : UIViewController <UIGestureRecognizerDelegate>
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,strong) UILabel *counter;
@property(nonatomic,strong) UILabel *breakTitle;
@property(nonatomic,strong) UILabel *breakMessage;
@property(nonatomic,strong) UILabel *sectionLabel;
@property(nonatomic,strong) UIButton *positionButton;
@property(nonatomic,strong) UIButton *otherToggle;
@property(nonatomic,strong) UITextView *body;
@property(nonatomic,strong) CSInkView *inkView;
@property(nonatomic,strong) UIButton *inkMode;
@property(nonatomic,strong) UIButton *inkUndo;
@property(nonatomic,strong) UIButton *inkClear;
@property(nonatomic,copy) NSString *inkKey;
@property(nonatomic,assign) BOOL scrollNotes;
@property(nonatomic,strong) UITextView *otherBody;
@property(nonatomic,strong) UITextView *triggerBody;
@property(nonatomic,strong) CSEntranceView *entranceMap;
@property(nonatomic,strong) UILabel *upNextHeading;
@property(nonatomic,strong) UITextView *upNextTrigger;
@property(nonatomic,strong) UITextView *upNextMine;
@property(nonatomic,strong) UITextView *upNextOthers;
@property(nonatomic,strong) UIButton *previous;
@property(nonatomic,strong) UIButton *next;
@property(nonatomic,assign) BOOL oldIdle;
@property(nonatomic,strong) NSData *navStops;
@property(nonatomic,assign) NSInteger navSpot;
@property(nonatomic,assign) BOOL navOthers;
@end
@implementation CSShow
- (UITextView *)panel {UITextView *v=[UITextView new];v.backgroundColor=Surface();v.indicatorStyle=Dark()?UIScrollViewIndicatorStyleWhite:UIScrollViewIndicatorStyleBlack;ThemeSurface(v,Surface());v.editable=NO;v.selectable=NO;v.textContainerInset=UIEdgeInsetsMake(CSInset,CSInset,CSInset,CSInset);v.textContainer.lineFragmentPadding=0;[self.view addSubview:v];return v;}
- (UILabel *)label:(CGFloat)size color:(UIColor *)color {UILabel *l=[UILabel new];l.textColor=color;l.font=[UIFont boldSystemFontOfSize:size];l.textAlignment=NSTextAlignmentCenter;l.adjustsFontSizeToFitWidth=YES;[self.view addSubview:l];return l;}
- (void)viewDidLoad {
    [super viewDidLoad];self.title=self.sheet[@"name"];self.view.backgroundColor=Canvas();
    self.breakTitle=[self label:48 color:Accent()];self.breakTitle.numberOfLines=2;self.breakMessage=[self label:23 color:Ink()];self.breakMessage.numberOfLines=0;
    self.sectionLabel=[self label:20 color:Muted()];self.counter=[self label:26 color:Accent()];
    self.positionButton=[self button:@"Your position" action:@selector(choosePosition) color:ActionFill()];self.positionButton.titleLabel.font=[UIFont boldSystemFontOfSize:17];self.positionButton.titleLabel.adjustsFontSizeToFitWidth=YES;self.positionButton.titleLabel.minimumScaleFactor=.55;
    self.otherToggle=[self button:@"Other spot" action:@selector(toggleOther) color:Raised()];self.otherToggle.titleLabel.font=[UIFont boldSystemFontOfSize:17];
    self.triggerBody=[self panel];ThemeSurface(self.triggerBody,Surface());self.entranceMap=[[CSEntranceView alloc] initWithFrame:CGRectZero];self.entranceMap.hidden=YES;[self.view addSubview:self.entranceMap];self.body=[self panel];self.otherBody=[self panel];self.previous=[self button:@"Previous" action:@selector(back) color:Raised()];self.next=[self button:@"GO / Next" action:@selector(advance) color:ActionFill()];
    self.inkMode=[self button:@"Scroll notes" action:@selector(toggleInkMode) color:Raised()];self.inkUndo=[self button:@"Undo ink" action:@selector(undoInk) color:Raised()];self.inkClear=[self button:@"Clear ink" action:@selector(clearInk) color:Raised()];
    for(UIButton *b in @[self.inkMode,self.inkUndo,self.inkClear]){b.titleLabel.font=[UIFont boldSystemFontOfSize:16];b.titleLabel.adjustsFontSizeToFitWidth=YES;b.titleLabel.minimumScaleFactor=.7;}
    self.inkView=[[CSInkView alloc] initWithFrame:CGRectZero];[self.view addSubview:self.inkView];
    __weak CSShow *weakSelf=self;self.inkView.tapped=^(CGPoint point){CSShow *v=weakSelf;if(!v||v.presentedViewController||OnActBreak(v.sheet))return;CGPoint p=[v.inkView convertPoint:point toView:v.view];if(p.x<v.view.bounds.size.width/3.0){if(v.previous.enabled)[v back];}else if(v.next.enabled)[v advance];};
    self.inkView.finishedStroke=^(NSData *stroke){[weakSelf saveStroke:stroke];};
    self.upNextHeading=[self label:14 color:Muted()];self.upNextHeading.textAlignment=NSTextAlignmentLeft;self.upNextHeading.minimumScaleFactor=.65;
    self.upNextTrigger=[self panel];self.upNextMine=[self panel];self.upNextOthers=[self panel];
    for(UITextView *v in @[self.upNextTrigger,self.upNextMine,self.upNextOthers]){ThemeSurface(v,Surface());v.textContainerInset=UIEdgeInsetsMake(CSGap,CSGap,CSGap,CSGap);v.textContainer.lineFragmentPadding=0;v.scrollEnabled=YES;}
    self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc] initWithTitle:@"Jump" style:UIBarButtonItemStylePlain target:self action:@selector(jump)],[[UIBarButtonItem alloc] initWithTitle:@"Restart" style:UIBarButtonItemStylePlain target:self action:@selector(restart)]];
    UITapGestureRecognizer *tap=[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapCue:)];
    tap.delegate=self;tap.numberOfTapsRequired=1;tap.numberOfTouchesRequired=1;tap.cancelsTouchesInView=YES;
    // Do not turn vertical scrolling of long instructions into cue advances.
    for(UITextView *panel in @[self.body,self.otherBody,self.triggerBody,self.upNextTrigger,self.upNextMine,self.upNextOthers])[tap requireGestureRecognizerToFail:panel.panGestureRecognizer];
    [self.view addGestureRecognizer:tap];
    self.previous.accessibilityHint=@"Previous cue. You can also tap the left third of the show.";
    self.next.accessibilityHint=@"Next cue. You can also tap the right two thirds of the show.";
    [self render];
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch{
    for(UIView *v=touch.view;v&&v!=self.view;v=v.superview)if(v==self.inkView||[v isKindOfClass:[UIControl class]]||[v isKindOfClass:[UINavigationBar class]]||[v isKindOfClass:[UIToolbar class]])return NO;
    return self.presentedViewController==nil;
}
- (void)tapCue:(UITapGestureRecognizer *)tap{
    if(tap.state!=UIGestureRecognizerStateRecognized||self.presentedViewController||OnActBreak(self.sheet))return;
    CGPoint point=[tap locationInView:self.view];
    if(point.x<self.view.bounds.size.width/3.0){if(self.previous.enabled)[self back];}
    else if(self.next.enabled)[self advance];
}
- (UIButton *)button:(NSString *)title action:(SEL)action color:(UIColor *)color {UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];ThemeButton(b,[color isEqual:ActionFill()]);b.titleLabel.font=[UIFont boldSystemFontOfSize:20];[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];return b;}
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];self.oldIdle=[UIApplication sharedApplication].idleTimerDisabled;[UIApplication sharedApplication].idleTimerDisabled=YES;ApplyChrome(self.navigationController);}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setObject:self.sheet[@"syncID"] forKey:ActiveShowKey];SaveProgress(self.sheet);}
- (void)viewWillDisappear:(BOOL)animated {[super viewWillDisappear:animated];[self.inkView cancelStroke];[UIApplication sharedApplication].idleTimerDisabled=self.oldIdle;SaveProgress(self.sheet);}
- (void)didMoveToParentViewController:(UIViewController *)parent{[super didMoveToParentViewController:parent];if(!parent){NSUserDefaults *d=[NSUserDefaults standardUserDefaults];if([[d stringForKey:ActiveShowKey] isEqual:self.sheet[@"syncID"]]){[d removeObjectForKey:ActiveShowKey];}}}
- (void)viewDidLayoutSubviews{
    [super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height,top=self.topLayoutGuide.length,bottom=self.bottomLayoutGuide.length;
    CGFloat height=MAX(0,h-top-bottom);
    BOOL tools=!self.inkMode.hidden,preview=!self.upNextHeading.hidden,trigger=!self.triggerBody.hidden;
    CGFloat mapWidth=self.entranceMap.hidden?0:MIN(224,(w-2*CSPad)*.40);CGFloat desired=trigger?[self.triggerBody sizeThatFits:CGSizeMake(MAX(1,w-2*CSPad-(mapWidth?mapWidth+CSGap:0)),CGFLOAT_MAX)].height:0;if(mapWidth)desired=MAX(112,desired);
    CSShowMetrics m=CSShowLayout(height,preview,trigger,tools,w<700,desired);
    CGFloat pad=m.pad,gap=m.gap,width=MAX(0,w-2*pad),navY=h-bottom-pad-m.nav,bw=CSColumn(width,2,gap);
    self.previous.frame=CGRectMake(pad,navY,bw,m.nav);self.next.frame=CGRectMake(pad+bw+gap,navY,bw,m.nav);
    if(!self.breakTitle.hidden){
        CGFloat contentTop=top+pad,contentHeight=MAX(0,navY-gap-contentTop),middle=contentTop+contentHeight/2;
        CGFloat titleH=MIN(96,contentHeight*.42),messageH=MIN(100,contentHeight*.42);
        self.breakTitle.frame=CGRectMake(pad,middle-titleH-gap/2,width,titleH);self.breakMessage.frame=CGRectMake(pad,middle+gap/2,width,messageH);return;
    }
    CGFloat y=top+pad;
    CGFloat labelH=24;self.sectionLabel.frame=CGRectMake(pad,y,width,labelH);self.counter.frame=CGRectMake(pad,y+labelH,width,MAX(0,m.header-labelH));y+=m.header+gap;
    CGFloat controlW=self.otherToggle.hidden?width:CSColumn(width,2,gap);
    self.positionButton.frame=CGRectMake(pad,y,controlW,m.control);self.otherToggle.frame=CGRectMake(pad+controlW+gap,y,controlW,m.control);y+=m.control+gap;
    if(trigger){CGFloat textWidth=MAX(1,width-(mapWidth?mapWidth+gap:0));self.triggerBody.frame=CGRectMake(pad,y,textWidth,m.trigger);if(mapWidth)self.entranceMap.frame=CGRectMake(pad+textWidth+gap,y,mapWidth,m.trigger);self.triggerBody.scrollEnabled=YES;y+=m.trigger+gap;}
    if(tools){CGFloat tw=CSColumn(width,3,gap);self.inkMode.frame=CGRectMake(pad,y,tw,m.tools);self.inkUndo.frame=CGRectMake(pad+tw+gap,y,tw,m.tools);self.inkClear.frame=CGRectMake(pad+2*(tw+gap),y,tw,m.tools);y+=m.tools+gap;}
    CGFloat end=navY-gap;
    if(preview){CGFloat stripY=end-m.preview;self.upNextHeading.frame=CGRectMake(pad,stripY-24,width,20);NSInteger cols=self.upNextOthers.hidden?2:3;CGFloat column=CSColumn(width,(int)cols,gap);
        self.upNextTrigger.frame=CGRectMake(pad,stripY,column,m.preview);self.upNextMine.frame=CGRectMake(pad+column+gap,stripY,column,m.preview);self.upNextOthers.frame=CGRectMake(pad+2*(column+gap),stripY,column,m.preview);end=stripY-24-gap;
    }
    CGFloat avail=MAX(0,end-y);
    if(self.otherBody.hidden)self.body.frame=CGRectMake(pad,y,width,avail);
    else if(w>=700){CGFloat column=CSColumn(width,2,gap);self.body.frame=CGRectMake(pad,y,column,avail);self.otherBody.frame=CGRectMake(pad+column+gap,y,column,avail);}
    else{CGFloat ph=CSColumn(avail,2,gap);self.body.frame=CGRectMake(pad,y,width,ph);self.otherBody.frame=CGRectMake(pad,y+ph+gap,width,ph);}
    if(!CGRectEqualToRect(self.inkView.frame,self.body.frame)){[self.inkView cancelStroke];self.inkView.frame=self.body.frame;[self.inkView setNeedsDisplay];}
}
- (NSArray *)currentInk{
    id stored=self.sheet[@"ink"][self.inkKey?:@""];if(![stored isKindOfClass:[NSArray class]])return @[];
    NSMutableArray *valid=[NSMutableArray array];for(id stroke in stored){if(valid.count>=InkStrokeLimit)break;if([stroke isKindOfClass:[NSData class]]&&[stroke length]>=2*sizeof(CSInkPoint)&&[stroke length]%sizeof(CSInkPoint)==0&&[stroke length]<=InkPointLimit*sizeof(CSInkPoint))[valid addObject:stroke];}return valid;
}
- (void)refreshInk{
    self.inkView.strokes=[self currentInk];self.inkView.hidden=self.body.hidden||self.scrollNotes||!self.inkKey.length;
    self.inkUndo.enabled=self.inkClear.enabled=self.inkView.strokes.count>0;
    self.body.scrollEnabled=self.scrollNotes;
    [self.inkMode setTitle:self.scrollNotes?@"Draw over cue":@"Scroll notes" forState:UIControlStateNormal];
}
- (void)toggleInkMode{
    [self.inkView cancelStroke];self.scrollNotes=!self.scrollNotes;
    if(!self.scrollNotes)[self.body setContentOffset:CGPointZero animated:NO];[self refreshInk];
}
- (BOOL)storeInk:(NSArray *)strokes{
    if(!self.inkKey.length)return NO;
    NSMutableDictionary *all=[self.sheet[@"ink"] mutableCopy]?:[NSMutableDictionary dictionary];
    if(strokes.count)all[self.inkKey]=[strokes copy];else [all removeObjectForKey:self.inkKey];
    NSUInteger bytes=0;for(id key in all){id value=all[key];if(![value isKindOfClass:[NSArray class]])continue;for(id stroke in value)if([stroke isKindOfClass:[NSData class]]){bytes+=[stroke length];if(bytes>InkSheetBytes)return NO;}}
    self.sheet[@"ink"]=all;[[CSStore shared] save];[self refreshInk];return YES;
}
- (void)saveStroke:(NSData *)stroke{
    if(self.inkView.hidden||!self.inkKey.length)return;
    NSMutableArray *strokes=[[self currentInk] mutableCopy];if(strokes.count>=InkStrokeLimit){Alert(self,@"Drawing limit reached",@"Undo or clear ink on this cue before adding more.");return;}
    [strokes addObject:stroke];if(![self storeInk:strokes])Alert(self,@"Annotation storage full",@"Clear ink on some cues before drawing more. Existing annotations are safe.");
}
- (void)undoInk{NSMutableArray *strokes=[[self currentInk] mutableCopy];if(strokes.count){[strokes removeLastObject];[self storeInk:strokes];}}
- (void)clearInk{if([self currentInk].count)Confirm(self,@"Clear drawing?",@"Remove the ink on this cue and position only?",^{[self storeInk:@[]];});}
- (NSAttributedString *)panelText:(NSArray *)cues position:(NSInteger)p spot:(NSInteger)spot primary:(BOOL)primary {
    NSMutableAttributedString *text=[NSMutableAttributedString new];UIColor *white=Ink(),*muted=Muted(),*teal=Accent();
    void (^line)(NSString *,CGFloat,UIColor *,BOOL)=^(NSString *s,CGFloat size,UIColor *color,BOOL bold){[text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size],NSForegroundColorAttributeName:color}]];};
    line([[NSString stringWithFormat:@"%@ %@\n\n",primary?@"YOUR":@"OTHER",PositionName(self.sheet,spot)] uppercaseString],18,primary?teal:muted,YES);
    NSInteger n=cues.count;if(p>=n){line(n?@"Show complete.":@"No cues.",28,white,YES);return text;}
    NSDictionary *c=cues[p];if(PositionExplicit(c,spot)&&!PositionAssigned(c,spot)){line(@"Not assigned to this cue.",24,muted,YES);return text;}NSString *action=SpotTitle(c,spot),*notes=SpotNotes(c,spot);
    if(action.length){line(@"CURRENT ACTION\n",14,muted,YES);line([action stringByAppendingString:@"\n\n"],primary?34:27,white,YES);}
    else {line(@"No new action at this cue.\n\n",primary?28:24,muted,YES);}
    NSString *variables=VariableSummary(self.sheet,c,spot);if(variables.length){line(@"VARIABLES\n",14,muted,YES);line([variables stringByAppendingString:@"\n\n"],22,teal,YES);}
    if(notes.length){line(@"NOTES\n",14,muted,YES);line([notes stringByAppendingString:@"\n\n"],21,white,NO);}
    if(!action.length){for(NSInteger i=p-1;i>=0;i--){NSString *last=SpotTitle(cues[i],spot);if(last.length&&(!PositionExplicit(cues[i],spot)||PositionAssigned(cues[i],spot))){line(@"LAST RECORDED ACTION (REFERENCE)\n",14,muted,YES);line([NSString stringWithFormat:@"Cue %ld · %@\n\n",(long)i+1,last],20,muted,NO);break;}}}
    return text;
}
- (void)appendPreview:(NSMutableAttributedString *)text title:(NSString *)title value:(NSString *)value color:(UIColor *)color{
    if(text.length)[text appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n\n" attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:12]}]];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:[title stringByAppendingString:@"\n"] attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:12],NSForegroundColorAttributeName:color}]];
    [text appendAttributedString:[[NSAttributedString alloc] initWithString:value attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:16],NSForegroundColorAttributeName:Ink()}]];
}
- (void)ensureNavigation{
    NSInteger spot=SelectedPosition(self.sheet);BOOL all=ShowOtherPositions(self.sheet);
    if(!self.navStops||self.navSpot!=spot||self.navOthers!=all){self.navStops=NavigationStops(self.sheet);self.navSpot=spot;self.navOthers=all;}
}
- (int)navigationEvent:(BOOL)forward{
    [self ensureNavigation];NSInteger p=[self.sheet[@"position"] integerValue];int current=CSNavEvent((int)p,OnActBreak(self.sheet));const int *events=self.navStops.bytes;size_t count=self.navStops.length/sizeof(int);
    return forward?CSNavNext(events,count,current):CSNavPrevious(events,count,current);
}
- (void)applyNavigationEvent:(int)event{
    NSInteger p=CSNavIndex(event);self.sheet[@"position"]=@(p);if(CSNavIsBreak(event))self.sheet[@"actBreak"]=@(p);else [self.sheet removeObjectForKey:@"actBreak"];[self render];
}
- (void)renderUpcoming:(NSArray *)cues position:(NSInteger)p spot:(NSInteger)spot{
    BOOL visible=p<(NSInteger)cues.count;
    self.upNextHeading.hidden=!visible;self.upNextTrigger.hidden=!visible;self.upNextMine.hidden=!visible;self.upNextOthers.hidden=!visible||self.otherBody.hidden;
    if(!visible)return;
    int event=[self navigationEvent:YES];NSInteger nextIndex=CSNavIndex(event);
    if(CSNavIsBreak(event)){
        self.upNextHeading.text=@"UP NEXT · END OF ACT";
        NSMutableAttributedString *msg=[NSMutableAttributedString new];[self appendPreview:msg title:@"ACT COMPLETE" value:[NSString stringWithFormat:@"Continue to Act %ld when ready.",(long)Act(cues[nextIndex+1])] color:Accent()];
        self.upNextTrigger.attributedText=msg;self.upNextMine.attributedText=nil;self.upNextOthers.attributedText=nil;return;
    }
    BOOL hasNext=nextIndex<(NSInteger)cues.count;NSDictionary *up=hasNext?cues[nextIndex]:nil;
    self.upNextHeading.text=hasNext?[NSString stringWithFormat:@"UP NEXT · CUE %ld · %@",(long)nextIndex+1,NamedSection(self.sheet,up)]:@"UP NEXT · END OF SHOW";
    NSMutableAttributedString *trigger=[NSMutableAttributedString new],*mine=[NSMutableAttributedString new],*others=[NSMutableAttributedString new];
    NSString *t=Str(up[@"trigger"]);if(EntranceIndex(up))t=[NSString stringWithFormat:@"%@%@Entrance: %@",t,t.length?@"\n":@"",EntranceLabel(up)];[self appendPreview:trigger title:@"TRIGGER / STANDBY" value:hasNext?(t.length?t:@"No trigger recorded"):@"Show complete" color:Muted()];
    NSString *a=PositionAssigned(up,spot)?SpotTitle(up,spot):@"";NSString *vars=PositionAssigned(up,spot)?VariableSummary(self.sheet,up,spot):@"";if(vars.length)a=[NSString stringWithFormat:@"%@%@%@",a,a.length?@"\n":@"",vars];[self appendPreview:mine title:[PositionName(self.sheet,spot) uppercaseString] value:hasNext?(a.length?a:@"No new action"):@"—" color:Accent()];
    for(NSInteger i=1;ShowOtherPositions(self.sheet)&&i<=PositionCount(self.sheet);i++){if(i==spot||!PositionAssigned(up,i))continue;NSString *action=SpotTitle(up,i);[self appendPreview:others title:[PositionName(self.sheet,i) uppercaseString] value:hasNext?(action.length?action:@"No new action"):@"—" color:Muted()];}
    self.upNextTrigger.attributedText=trigger;self.upNextMine.attributedText=mine;self.upNextOthers.attributedText=others;
    for(UITextView *v in @[self.upNextTrigger,self.upNextMine,self.upNextOthers])[v setContentOffset:CGPointZero animated:NO];
}
- (void)render {
    NSArray *cues=self.sheet[@"cues"];NSInteger n=cues.count,p=MAX(0,MIN([self.sheet[@"position"] integerValue],n)),spot=SelectedPosition(self.sheet);self.sheet[@"position"]=@(p);
    if(!ShowOtherPositions(self.sheet)){[self ensureNavigation];const int *events=self.navStops.bytes;NSUInteger count=self.navStops.length/sizeof(int);int current=CSNavEvent((int)p,OnActBreak(self.sheet));int event=CSNavAtOrAfter(events,count,current);p=CSNavIndex(event);self.sheet[@"position"]=@(p);if(CSNavIsBreak(event))self.sheet[@"actBreak"]=@(p);else [self.sheet removeObjectForKey:@"actBreak"];}
    BOOL intermission=OnActBreak(self.sheet),complete=n>0&&p==n,notice=intermission||complete;
    if(!intermission)[self.sheet removeObjectForKey:@"actBreak"];
    self.breakTitle.hidden=!notice;self.breakMessage.hidden=!notice;
    self.sectionLabel.hidden=notice;self.counter.hidden=notice;self.positionButton.hidden=notice;self.body.hidden=notice;
    [self.inkView cancelStroke];self.inkMode.hidden=notice||p>=n;self.inkUndo.hidden=notice||p>=n;self.inkClear.hidden=notice||p>=n;
    if(notice||p>=n){self.inkView.hidden=YES;self.inkKey=@"";}
    else{NSString *key=InkKey(cues,p,spot);if(![self.inkKey isEqual:key])self.scrollNotes=NO;self.inkKey=key;}
    if(notice){
        for(UIView *v in @[self.otherToggle,self.triggerBody,self.entranceMap,self.otherBody,self.upNextHeading,self.upNextTrigger,self.upNextMine,self.upNextOthers])v.hidden=YES;
        self.breakTitle.text=intermission?[NSString stringWithFormat:@"END OF ACT %ld",(long)Act(cues[p])]:@"SHOW COMPLETE";
        self.breakMessage.text=intermission?[NSString stringWithFormat:@"Act %ld is complete.\nContinue to Act %ld when ready.",(long)Act(cues[p]),(long)Act(cues[p+1])]:@"All cues completed.";
        [self.previous setTitle:@"Previous cue" forState:UIControlStateNormal];[self.next setTitle:intermission?[NSString stringWithFormat:@"Start Act %ld",(long)Act(cues[p+1])]:@"Complete" forState:UIControlStateNormal];
        self.previous.enabled=[self navigationEvent:NO]!=CSNavEvent((int)p,intermission);self.previous.alpha=self.previous.enabled?1:.5;self.next.enabled=intermission;self.next.alpha=intermission?1:.5;[self.view setNeedsLayout];SaveProgress(self.sheet);return;
    }
    [self.previous setTitle:@"Previous" forState:UIControlStateNormal];[self.next setTitle:@"GO / Next" forState:UIControlStateNormal];
    self.sectionLabel.text=p<n?NamedSection(self.sheet,cues[p]):@" ";self.counter.text=p<n?[NSString stringWithFormat:@"CUE %ld OF %ld",(long)p+1,(long)n]:(n?@"SHOW COMPLETE":@"NO CUES");
    NSString *trigger=p<n?Str(cues[p][@"trigger"]):@"";
    NSInteger entrance=p<n?EntranceIndex(cues[p]):0;self.entranceMap.entrance=entrance;self.entranceMap.hidden=!entrance;self.triggerBody.hidden=!trigger.length&&!entrance;
    NSMutableAttributedString *triggerText=[[NSMutableAttributedString alloc] initWithString:@"SHARED TRIGGER / STANDBY\n" attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:14],NSForegroundColorAttributeName:Accent()}];
    [triggerText appendAttributedString:[[NSAttributedString alloc] initWithString:trigger attributes:@{NSFontAttributeName:[UIFont boldSystemFontOfSize:26],NSForegroundColorAttributeName:Ink()}]];
    self.triggerBody.attributedText=triggerText;[self.triggerBody setContentOffset:CGPointZero animated:NO];
    self.body.attributedText=[self panelText:cues position:p spot:spot primary:YES];
    NSMutableAttributedString *others=[NSMutableAttributedString new];
    for(NSInteger i=1;ShowOtherPositions(self.sheet)&&i<=PositionCount(self.sheet);i++){if(i==spot)continue;if(others.length)[others appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n\n────────────────\n\n" attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:15],NSForegroundColorAttributeName:Muted()}]];[others appendAttributedString:[self panelText:cues position:p spot:i primary:NO]];}
    self.otherBody.attributedText=others;
    self.otherToggle.hidden=PositionCount(self.sheet)==1||CrewMode(self.sheet);
    self.otherBody.hidden=!ShowOtherPositions(self.sheet);
    [self renderUpcoming:cues position:p spot:spot];
    [self.otherToggle setTitle:self.otherBody.hidden?@"Show others":@"Hide others" forState:UIControlStateNormal];
    [self.positionButton setTitle:[@"I'm " stringByAppendingString:PositionDisplay(self.sheet,spot)] forState:UIControlStateNormal];
    [self.body setContentOffset:CGPointZero animated:NO];[self.otherBody setContentOffset:CGPointZero animated:NO];[self refreshInk];self.previous.enabled=[self navigationEvent:NO]!=CSNavEvent((int)p,NO);self.next.enabled=p<n;self.previous.alpha=self.previous.enabled?1:.5;self.next.alpha=p<n?1:.5;[self.view setNeedsLayout];SaveProgress(self.sheet);
}
- (void)choosePosition{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Your position" message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for(NSInteger i=1;i<=PositionCount(self.sheet);i++){NSString *name=PositionDisplay(self.sheet,i);if(i==SelectedPosition(self.sheet))name=[name stringByAppendingString:@" ✓"];[a addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){self.sheet[@"mySpot"]=@(i);[self.sheet removeObjectForKey:@"actBreak"];[self render];}]];}
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.sourceView=self.positionButton;a.popoverPresentationController.sourceRect=self.positionButton.bounds;[self presentViewController:a animated:YES completion:nil];
}
- (void)toggleOther {self.sheet[@"showOther"]=@(![self.sheet[@"showOther"] boolValue]);[self render];}
- (void)back {int current=CSNavEvent((int)[self.sheet[@"position"] integerValue],OnActBreak(self.sheet));int target=[self navigationEvent:NO];if(target!=current)[self applyNavigationEvent:target];}
- (void)advance {int current=CSNavEvent((int)[self.sheet[@"position"] integerValue],OnActBreak(self.sheet));int target=[self navigationEvent:YES];if(target!=current)[self applyNavigationEvent:target];}
- (void)restart {Confirm(self,@"Restart show?",@"This returns to Cue 1.",^{[self.sheet removeObjectForKey:@"actBreak"];self.sheet[@"position"]=@0;[self render];});}
- (void)jump {CSJump *v=[[CSJump alloc] initWithStyle:UITableViewStylePlain];v.cues=self.sheet[@"cues"];v.sheet=self.sheet;if(!ShowOtherPositions(self.sheet)){[self ensureNavigation];v.visibleEvents=self.navStops;}__weak CSShow *weakSelf=self;v.selected=^(NSInteger i){CSShow *s=weakSelf;if(s){[s.sheet removeObjectForKey:@"actBreak"];s.sheet[@"position"]=@(i);[s render];}};UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:v];nav.modalPresentationStyle=UIModalPresentationFormSheet;ApplyChrome(nav);[self presentViewController:nav animated:YES completion:nil];}
@end

static NSAttributedString *CueRowText(NSDictionary *cue,NSInteger number,NSDictionary *sheet) {
    NSMutableAttributedString *text=[NSMutableAttributedString new];
    NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new];paragraph.lineBreakMode=NSLineBreakByWordWrapping;paragraph.paragraphSpacing=4;
    void (^append)(NSString *,CGFloat,UIColor *,BOOL)=^(NSString *s,CGFloat size,UIColor *color,BOOL bold){
        if(text.length)[text appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n" attributes:@{NSFontAttributeName:[UIFont systemFontOfSize:16]}]];
        [text appendAttributedString:[[NSAttributedString alloc] initWithString:s attributes:@{NSFontAttributeName:bold?[UIFont boldSystemFontOfSize:size]:[UIFont systemFontOfSize:size],NSForegroundColorAttributeName:color,NSParagraphStyleAttributeName:paragraph}]];
    };
    append([NSString stringWithFormat:@"Cue %ld",(long)number],20,Ink(),YES);
    NSString *trigger=Str(cue[@"trigger"]);if(trigger.length)append([@"Trigger / standby · " stringByAppendingString:trigger],18,Accent(),YES);if(EntranceIndex(cue))append([@"Entrance · " stringByAppendingString:EntranceLabel(cue)],16,Accent(),YES);
    for(NSInteger spot=1;spot<=PositionCount(sheet);spot++){
        if(!PositionAssigned(cue,spot))continue;NSString *action=SpotTitle(cue,spot),*notes=SpotNotes(cue,spot);
        NSString *variables=VariableSummary(sheet,cue,spot);if(variables.length)append([NSString stringWithFormat:@"%@ · %@",PositionName(sheet,spot),variables],16,Accent(),YES);
        if(action.length)append([NSString stringWithFormat:@"%@ · %@",PositionName(sheet,spot),action],18,Ink(),YES);
        if(notes.length)append([NSString stringWithFormat:@"%@ notes · %@",PositionName(sheet,spot),notes],16,Muted(),NO);
    }
    return text;
}
static CGFloat CueTextWidth(CGFloat tableWidth,BOOL editing){return MAX(40,tableWidth-(editing?144:72));}
static CGFloat CueTextHeight(NSAttributedString *text,CGFloat width){
    CGRect r=[text boundingRectWithSize:CGSizeMake(width,CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin|NSStringDrawingUsesFontLeading context:nil];
    return ceil(r.size.height)+4;
}
@interface CSFullCueCell : UITableViewCell <UIGestureRecognizerDelegate>
@property(nonatomic,strong) UILabel *fullLabel;
@property(nonatomic,strong) UIView *foreground;
@property(nonatomic,strong) UIButton *deleteButton;
@property(nonatomic,strong) UIPanGestureRecognizer *swipe;
@property(nonatomic,assign) CGFloat tableWidth;
@property(nonatomic,assign) BOOL cueEditing;
@property(nonatomic,assign) CGFloat reveal;
@property(nonatomic,assign) CGFloat initialReveal;
@property(nonatomic,copy) void (^willReveal)(CSFullCueCell *);
@property(nonatomic,copy) void (^deleteCue)(void);
- (void)closeSwipe:(BOOL)animated;
@end
@implementation CSFullCueCell
- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier{
    if((self=[super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier])){
        self.contentView.clipsToBounds=YES;self.accessoryType=UITableViewCellAccessoryNone;self.editingAccessoryType=UITableViewCellAccessoryNone;
        self.deleteButton=[UIButton buttonWithType:UIButtonTypeCustom];self.deleteButton.backgroundColor=DestructiveFill();
        [self.deleteButton setTitle:@"Delete" forState:UIControlStateNormal];[self.deleteButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];self.deleteButton.titleLabel.font=[UIFont boldSystemFontOfSize:17];
        [self.deleteButton addTarget:self action:@selector(pressedDelete) forControlEvents:UIControlEventTouchUpInside];[self.contentView addSubview:self.deleteButton];
        self.foreground=[UIView new];self.foreground.backgroundColor=Surface();self.foreground.clipsToBounds=YES;[self.contentView addSubview:self.foreground];
        self.fullLabel=[UILabel new];self.fullLabel.numberOfLines=0;self.fullLabel.lineBreakMode=NSLineBreakByWordWrapping;[self.foreground addSubview:self.fullLabel];
        self.swipe=[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];self.swipe.delegate=self;self.swipe.maximumNumberOfTouches=1;self.swipe.cancelsTouchesInView=YES;[self.foreground addGestureRecognizer:self.swipe];
        self.deleteButton.hidden=YES;
    }return self;
}
- (CGFloat)actionWidth{return MIN(96,self.contentView.bounds.size.width);}
- (void)layoutSubviews{
    [super layoutSubviews];CGRect bounds=self.contentView.bounds;CGFloat action=[self actionWidth];self.reveal=MIN(self.reveal,action);
    self.deleteButton.frame=CGRectMake(bounds.size.width-action,0,action,bounds.size.height);
    self.foreground.backgroundColor=Surface();
    self.foreground.frame=CGRectMake(-self.reveal,0,bounds.size.width,bounds.size.height);
    CGFloat width=MAX(0,MIN(CueTextWidth(self.tableWidth,self.cueEditing)-24,bounds.size.width-48));
    self.fullLabel.frame=CGRectMake(2*CSPad,CSGap,width,MAX(0,bounds.size.height-2*CSGap));
}
- (void)closeSwipe:(BOOL)animated{
    self.reveal=0;[self setNeedsLayout];
    if(animated){[UIView animateWithDuration:.15 animations:^{[self layoutIfNeeded];} completion:^(BOOL finished){if(self.reveal==0)self.deleteButton.hidden=YES;}];}
    else{[self.foreground.layer removeAllAnimations];[self layoutIfNeeded];self.deleteButton.hidden=YES;}
}
- (void)setCueEditing:(BOOL)editing{
    _cueEditing=editing;if(editing)[self closeSwipe:NO];self.swipe.enabled=!editing;
}
- (void)prepareForReuse{[super prepareForReuse];self.willReveal=nil;self.deleteCue=nil;self.initialReveal=0;[self closeSwipe:NO];}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture{
    if(gesture!=self.swipe||self.cueEditing)return NO;CGPoint v=[self.swipe velocityInView:self.contentView];return CSSwipeHorizontal(v.x,v.y,self.reveal>0);
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)a shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)b{
    return a==self.swipe&&[b.view isKindOfClass:[UITableView class]]&&b==((UITableView *)b.view).panGestureRecognizer;
}
- (void)drag:(UIPanGestureRecognizer *)pan{
    CGFloat width=[self actionWidth];if(width<=0)return;
    if(pan.state==UIGestureRecognizerStateBegan){self.initialReveal=self.reveal;if(self.willReveal)self.willReveal(self);self.deleteButton.hidden=NO;}
    if(pan.state==UIGestureRecognizerStateBegan||pan.state==UIGestureRecognizerStateChanged){
        self.reveal=CSSwipeOffset(self.initialReveal,[pan translationInView:self.contentView].x,width);[self setNeedsLayout];[self layoutIfNeeded];
    }else if(pan.state==UIGestureRecognizerStateEnded){
        if(CSSwipeFinish(self.reveal,width,[pan velocityInView:self.contentView].x)){self.reveal=width;[self setNeedsLayout];[UIView animateWithDuration:.15 animations:^{[self layoutIfNeeded];}];}
        else [self closeSwipe:YES];
    }else if(pan.state==UIGestureRecognizerStateCancelled||pan.state==UIGestureRecognizerStateFailed){[self closeSwipe:YES];}
}
- (void)pressedDelete{void (^callback)(void)=self.deleteCue;[self closeSwipe:YES];if(callback)callback();}
@end

@interface CSCues : CSThemedTable
@property(nonatomic,strong) NSMutableDictionary *sheet;
@property(nonatomic,strong) NSMutableArray *starts;
@property(nonatomic,strong) NSMutableArray *groups;
@property(nonatomic,strong) NSCache *rowTexts;
@property(nonatomic,strong) NSCache *rowHeights;
@property(nonatomic,strong) NSMutableSet *closedActs;
@property(nonatomic,strong) NSMutableSet *closedScenes;
@property(nonatomic,strong) UIBarButtonItem *addButton;
@property(nonatomic,strong) UIBarButtonItem *undoButton;
@property(nonatomic,strong) UIBarButtonItem *redoButton;
@property(nonatomic,strong) UIBarButtonItem *reorderButton;
@property(nonatomic,weak) CSFullCueCell *openSwipe;
@property(nonatomic,assign) BOOL reordering;
@end
@implementation CSCues
- (NSMutableArray *)cues{return self.sheet[@"cues"];}
- (void)viewDidLoad {[super viewDidLoad];self.title=self.sheet[@"name"];self.tableView.rowHeight=85;self.tableView.estimatedRowHeight=100;self.rowTexts=[NSCache new];self.rowTexts.countLimit=300;self.rowHeights=[NSCache new];self.rowHeights.countLimit=1200;self.closedActs=[NSMutableSet setWithArray:self.sheet[@"collapsedActs"]?:@[]];self.closedScenes=[NSMutableSet setWithArray:self.sheet[@"collapsedScenes"]?:@[]];self.addButton=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addMenu)];self.reorderButton=[[UIBarButtonItem alloc] initWithTitle:@"Edit" style:UIBarButtonItemStylePlain target:self action:@selector(toggleReordering)];self.navigationItem.rightBarButtonItems=@[self.addButton,self.reorderButton];self.undoButton=[[UIBarButtonItem alloc] initWithTitle:@"Undo" style:UIBarButtonItemStylePlain target:self action:@selector(undoEdit)];self.redoButton=[[UIBarButtonItem alloc] initWithTitle:@"Redo" style:UIBarButtonItemStylePlain target:self action:@selector(redoEdit)];self.toolbarItems=@[self.undoButton,self.redoButton,[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],[[UIBarButtonItem alloc] initWithTitle:@"Sheet settings" style:UIBarButtonItemStylePlain target:self action:@selector(settings)],[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],[[UIBarButtonItem alloc] initWithTitle:@"Show mode" style:UIBarButtonItemStyleDone target:self action:@selector(show)]];}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:NO animated:animated];[self refresh];}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];[self.navigationController setToolbarHidden:YES animated:animated];}
- (NSString *)actKey:(NSDictionary *)cue{return [NSString stringWithFormat:@"%ld",(long)Act(cue)];}
- (NSString *)sceneKey:(NSDictionary *)cue{return SceneKey(cue);}
- (void)buildGroups{
    self.groups=[NSMutableArray array];
    if(!self.reordering){
        NSArray *plan=ScenePlan(self.sheet);NSInteger cursor=0;
        NSInteger i=0;
        NSInteger actCount=ActCount(self.sheet);for(NSInteger act=1;act<=actCount;act++){
            NSInteger actEnd=i;while(actEnd<(NSInteger)plan.count&&Act(plan[actEnd])==act)actEnd++;
            NSDictionary *first=@{@"act":@(act)};NSString *ak=[self actKey:first];BOOL folded=[self.closedActs containsObject:ak];NSInteger begin=cursor;while(cursor<(NSInteger)self.cues.count&&Act(self.cues[cursor])==act)cursor++;
            NSMutableArray *rows=[NSMutableArray arrayWithObject:@{@"kind":@"act",@"section":first,@"count":@(cursor-begin),@"sceneCount":@(actEnd-i),@"key":ak,@"closed":@(folded)}];
            if(!folded){NSInteger k=begin;for(NSInteger j=i;j<actEnd;j++){NSDictionary *section=plan[j];NSInteger start=k;while(k<cursor&&SameSection(section,self.cues[k]))k++;NSString *sk=SceneKey(section);BOOL closed=[self.closedScenes containsObject:sk];[rows addObject:@{@"kind":@"scene",@"section":section,@"count":@(k-start),@"key":sk,@"closed":@(closed)}];if(!closed)for(NSInteger x=start;x<k;x++)[rows addObject:@{@"kind":@"cue",@"index":@(x),@"key":sk}];}}
            [self.groups addObject:rows];i=actEnd;
        }return;
    }
    NSInteger count=self.cues.count,i=0;
    while(i<count){
        NSDictionary *first=self.cues[i];NSInteger actEnd=i+1;while(actEnd<count&&Act(self.cues[actEnd])==Act(first))actEnd++;
        NSString *ak=[self actKey:first];BOOL folded=!self.reordering&&[self.closedActs containsObject:ak];
        NSMutableArray *rows=[NSMutableArray arrayWithObject:@{@"kind":@"act",@"index":@(i),@"count":@(actEnd-i),@"key":ak,@"closed":@(folded)}];
        if(!folded){
            NSInteger j=i;while(j<actEnd){
                NSDictionary *cue=self.cues[j];NSInteger sceneEnd=j+1;while(sceneEnd<actEnd&&SameSection(cue,self.cues[sceneEnd]))sceneEnd++;
                NSString *sk=[self sceneKey:cue];BOOL closed=!self.reordering&&[self.closedScenes containsObject:sk];
                [rows addObject:@{@"kind":@"scene",@"index":@(j),@"count":@(sceneEnd-j),@"key":sk,@"closed":@(closed)}];
                if(!closed)for(NSInteger k=j;k<sceneEnd;k++)[rows addObject:@{@"kind":@"cue",@"index":@(k),@"key":sk}];
                j=sceneEnd;
            }
        }
        [self.groups addObject:rows];i=actEnd;
    }
    if(self.reordering&&self.groups.count){NSMutableArray *flat=[NSMutableArray array];for(NSArray *rows in self.groups)[flat addObjectsFromArray:rows];self.groups=[NSMutableArray arrayWithObject:flat];}
}
- (void)closeOpenSwipe:(BOOL)animated{[self.openSwipe closeSwipe:animated];self.openSwipe=nil;}
- (void)refresh {[self closeOpenSwipe:NO];[self.rowTexts removeAllObjects];[self.rowHeights removeAllObjects];self.title=self.reordering?@"Move cues":self.sheet[@"name"];self.undoButton.enabled=CanHistory(SheetScope(self.sheet),NO);self.redoButton.enabled=CanHistory(SheetScope(self.sheet),YES);self.undoButton.accessibilityLabel=[@"Undo " stringByAppendingString:HistoryTitle(SheetScope(self.sheet),NO)];self.redoButton.accessibilityLabel=[@"Redo " stringByAppendingString:HistoryTitle(SheetScope(self.sheet),YES)];[self buildGroups];[self.tableView reloadData];UIBarButtonItem *show=self.toolbarItems.lastObject;show.enabled=self.cues.count>0;NSInteger p=[self.sheet[@"position"] integerValue];show.title=OnActBreak(self.sheet)?@"Resume intermission":p>0&&p<(NSInteger)self.cues.count?[NSString stringWithFormat:@"Resume cue %ld",(long)p+1]:p>0&&p==(NSInteger)self.cues.count?@"Show complete":@"Show mode";UILabel *empty=[UILabel new];empty.text=@"No scenes yet. Tap + to plan your scenes.";empty.textAlignment=NSTextAlignmentCenter;empty.textColor=Muted();empty.numberOfLines=0;self.tableView.backgroundView=self.groups.count?nil:empty;}
- (void)stepHistory:(BOOL)redo{
    [self setReorderingMode:NO];if(!RestoreEdit(self.sheet,redo)){[self refresh];Alert(self,@"History unavailable",@"The show has changed since this edit was recorded.");return;}[self refresh];
}
- (void)undoEdit{[self stepHistory:NO];}
- (void)redoEdit{[self stepHistory:YES];}
- (void)labelScene:(NSDictionary *)cue{
    NSString *key=SceneKey(cue);UIAlertController *a=[UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Name Scene %@",SceneNumber(cue)] message:@"Leave blank to remove the scene label. The act and scene numbers stay the same." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"e.g. Village square";f.text=SceneLabel(self.sheet,cue);f.keyboardAppearance=Dark()?UIKeyboardAppearanceDark:UIKeyboardAppearanceDefault;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){NSDictionary *before=EditSnapshot(self.sheet);NSMutableDictionary *names=[self.sheet[@"sceneNames"] mutableCopy]?:[NSMutableDictionary dictionary];NSString *name=Clean(a.textFields.firstObject.text);if(name.length>512){Alert(self,@"Scene label too long",@"Use no more than 512 characters.");return;}if(name.length)names[key]=name;else [names removeObjectForKey:key];self.sheet[@"sceneNames"]=names;RecordEdit(self.sheet,before,@"Scene label");[[CSStore shared] save];[self refresh];}]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)settings{
    ConfigureSheet(self,self.sheet,NO,^{self.title=self.sheet[@"name"];[[CSStore shared] save];[self refresh];});
}
- (void)show {if(!self.cues.count)return;[self setReorderingMode:NO];CSShow *vc=[CSShow new];vc.sheet=self.sheet;[self.navigationController pushViewController:vc animated:YES];}
- (void)manageAct:(NSInteger)act{[self setReorderingMode:NO];CSSceneManager *v=[[CSSceneManager alloc] initWithStyle:UITableViewStylePlain];v.sheet=self.sheet;v.actNumber=act;[self.navigationController pushViewController:v animated:YES];}
- (void)manageScenes{
    [self setReorderingMode:NO];CSSceneManager *v=[[CSSceneManager alloc] initWithStyle:UITableViewStylePlain];v.sheet=self.sheet;[self.navigationController pushViewController:v animated:YES];
}
- (void)addMenu{
    [self setReorderingMode:NO];NSArray *plan=ScenePlan(self.sheet);if(!plan.count){[self manageScenes];return;}
    NSDictionary *seed=self.cues.lastObject?:plan.firstObject;[self editCueAt:NSNotFound defaults:seed];
}
- (void)editCueAt:(NSUInteger)index defaults:(NSDictionary *)defaults {
    CSEditor *vc=[CSEditor new];vc.sheet=self.sheet;vc.defaults=defaults;if(index!=NSNotFound)vc.cue=self.cues[index];__weak CSCues *weakSelf=self;
    vc.completion=^(NSDictionary *cue,BOOL following){
        CSCues *s=weakSelf;if(!s)return;
        NSDictionary *before=EditSnapshot(s.sheet);NSInteger oldPosition=[s.sheet[@"position"] integerValue];id current=oldPosition>=0&&oldPosition<(NSInteger)s.cues.count?s.cues[oldPosition]:nil;
        if(index==NSNotFound){[s.cues addObject:[cue mutableCopy]];SortCues(s.cues);[s.closedActs removeObject:[s actKey:cue]];[s.closedScenes removeObject:[s sceneKey:cue]];[s saveFolds];}
        else if(index<s.cues.count){NSDictionary *old=s.cues[index];BOOL changed=!SameSection(old,cue);if(changed&&following){for(NSUInteger i=index+1;i<s.cues.count&&SameSection(old,s.cues[i]);i++){NSMutableDictionary *c=s.cues[i];c[@"act"]=cue[@"act"];c[@"scene"]=cue[@"scene"];}}
            NSMutableDictionary *replacement=[cue mutableCopy];s.cues[index]=replacement;if(current==old)current=replacement;if(changed)SortCues(s.cues);
        }
        NSUInteger newPosition=current?[s.cues indexOfObjectIdenticalTo:current]:NSNotFound;s.sheet[@"position"]=@(newPosition!=NSNotFound?newPosition:MIN(MAX(0,oldPosition),(NSInteger)s.cues.count));
        RecordEdit(s.sheet,before,index==NSNotFound?@"Add cue":@"Edit cue");[[CSStore shared] save];[s refresh];
    };
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:vc];nav.modalPresentationStyle=UIModalPresentationFormSheet;ApplyChrome(nav);[self presentViewController:nav animated:YES completion:nil];
}
- (void)saveFolds{self.sheet[@"collapsedActs"]=self.closedActs.allObjects;self.sheet[@"collapsedScenes"]=self.closedScenes.allObjects;[[CSStore shared] save];}
- (NSDictionary *)row:(NSIndexPath *)p{if(!p||p.section<0||p.section>=(NSInteger)self.groups.count)return nil;NSArray *rows=self.groups[p.section];if(p.row<0||p.row>=(NSInteger)rows.count)return nil;return rows[p.row];}
- (BOOL)isCue:(NSIndexPath *)p{return [[self row:p][@"kind"] isEqual:@"cue"];}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t{return self.groups.count;}
- (NSInteger)global:(NSIndexPath *)p{return [[self row:p][@"index"] integerValue];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return section>=0&&section<(NSInteger)self.groups.count?[self.groups[section] count]:0;}
- (NSAttributedString *)cachedText:(NSInteger)i{
    NSNumber *key=@(i);NSAttributedString *text=[self.rowTexts objectForKey:key];if(!text){text=CueRowText(self.cues[i],i+1,self.sheet);[self.rowTexts setObject:text forKey:key];}return text;
}
- (CGFloat)tableView:(UITableView *)t heightForRowAtIndexPath:(NSIndexPath *)p{
    if(![self isCue:p])return [[[self row:p] objectForKey:@"kind"] isEqual:@"act"]?56:48;
    NSInteger i=[self global:p];NSString *key=[NSString stringWithFormat:@"%ld/%.1f/%d",(long)i,t.bounds.size.width,self.reordering];NSNumber *height=[self.rowHeights objectForKey:key];if(!height){height=@(MAX(54,CueTextHeight([self cachedText:i],MAX(40,CueTextWidth(t.bounds.size.width,self.reordering)-24))+24));[self.rowHeights setObject:height forKey:key];}return height.doubleValue;
}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)path {
    NSDictionary *row=[self row:path];NSInteger i=[self global:path];if(!row||(!row[@"section"]&&(i<0||i>=(NSInteger)self.cues.count)))return [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    if(![self isCue:path]){
        UITableViewCell *cell=[t dequeueReusableCellWithIdentifier:@"fold"];if(!cell)cell=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"fold"];
        BOOL act=[row[@"kind"] isEqual:@"act"],closed=[row[@"closed"] boolValue];NSDictionary *cue=row[@"section"]?:self.cues[i];
        cell.backgroundColor=act?Raised():Surface();
        cell.textLabel.font=[UIFont boldSystemFontOfSize:act?20:17];cell.textLabel.textColor=Ink();cell.indentationLevel=act?0:1;cell.indentationWidth=CSPad;
        NSString *label=act?@"":SceneLabel(self.sheet,cue);cell.textLabel.text=[NSString stringWithFormat:@"%@  %@ %@%@",closed?@"▸":@"▾",act?@"Act":@"Scene",act?[NSString stringWithFormat:@"%ld",(long)Act(cue)]:SceneNumber(cue),label.length?[@" · " stringByAppendingString:label]:@""];cell.textLabel.adjustsFontSizeToFitWidth=YES;cell.textLabel.minimumScaleFactor=.65;cell.accessoryType=act&&self.reordering?UITableViewCellAccessoryNone:UITableViewCellAccessoryDetailButton;cell.editingAccessoryType=cell.accessoryType;
        cell.detailTextLabel.text=self.reordering&&!act?@"Drop here · scene start":act&&[row[@"sceneCount"] integerValue]==0&&!self.reordering?@"Add scenes ›":[NSString stringWithFormat:@"%@ cues",row[@"count"]];cell.detailTextLabel.textColor=Muted();return cell;
    }
    CSFullCueCell *c=[t dequeueReusableCellWithIdentifier:@"fullCue"];if(!c)c=[[CSFullCueCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"fullCue"];
    c.fullLabel.attributedText=[self cachedText:i];c.tableWidth=t.bounds.size.width;c.cueEditing=self.reordering;id cue=self.cues[i];__weak CSCues *weakSelf=self;c.willReveal=^(CSFullCueCell *cell){CSCues *v=weakSelf;if(v.openSwipe!=cell)[v closeOpenSwipe:YES];v.openSwipe=cell;};c.deleteCue=^{[weakSelf confirmDeleteCue:cue];};[c setNeedsLayout];return c;
}
- (void)toggleReordering{[self setReorderingMode:!self.reordering];}
- (void)setReorderingMode:(BOOL)editing{
    if(self.reordering==editing)return;
    [self closeOpenSwipe:NO];self.reordering=editing;
    [super setEditing:editing animated:NO];self.reorderButton.title=editing?@"Done":@"Edit";[self refresh];
}
- (void)viewWillTransitionToSize:(CGSize)size withTransitionCoordinator:(id<UIViewControllerTransitionCoordinator>)coordinator{
    [super viewWillTransitionToSize:size withTransitionCoordinator:coordinator];[coordinator animateAlongsideTransition:nil completion:^(id<UIViewControllerTransitionCoordinatorContext> context){[self.tableView reloadData];}];
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{
    [t deselectRowAtIndexPath:p animated:YES];if(self.reordering)return;if(self.openSwipe){[self closeOpenSwipe:YES];return;}NSDictionary *r=[self row:p];if(!r)return;
    if([self isCue:p]){[self editCueAt:[self global:p] defaults:nil];return;}
    if([r[@"kind"] isEqual:@"act"]&&[r[@"sceneCount"] integerValue]==0){[self manageAct:Act(r[@"section"])];return;}
    NSMutableSet *set=[r[@"kind"] isEqual:@"act"]?self.closedActs:self.closedScenes;
    if([set containsObject:r[@"key"]])[set removeObject:r[@"key"]];else [set addObject:r[@"key"]];
    [self saveFolds];[self refresh];
}
- (void)tableView:(UITableView *)t accessoryButtonTappedForRowWithIndexPath:(NSIndexPath *)p{NSDictionary *row=[self row:p];if([row[@"kind"] isEqual:@"act"]&&!self.reordering)[self manageAct:Act(row[@"section"])];else if([row[@"kind"] isEqual:@"scene"])[self labelScene:row[@"section"]?:self.cues[[self global:p]]];}
// No native swipe/edit actions: iOS 9's editing transitions can invalidate the folded row model.
- (BOOL)tableView:(UITableView *)t canEditRowAtIndexPath:(NSIndexPath *)p{return self.reordering&&[self isCue:p];}
- (UITableViewCellEditingStyle)tableView:(UITableView *)t editingStyleForRowAtIndexPath:(NSIndexPath *)p{return UITableViewCellEditingStyleNone;}
- (BOOL)tableView:(UITableView *)t shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)p{return NO;}
- (BOOL)tableView:(UITableView *)t canMoveRowAtIndexPath:(NSIndexPath *)p{return self.reordering&&[self isCue:p];}
- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView{if(self.openSwipe&&self.openSwipe.swipe.state!=UIGestureRecognizerStateBegan&&self.openSwipe.swipe.state!=UIGestureRecognizerStateChanged)[self closeOpenSwipe:YES];}
- (NSIndexPath *)tableView:(UITableView *)t targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)source toProposedIndexPath:(NSIndexPath *)proposed {
    if(!self.reordering||source.section!=0||proposed.section!=0||proposed.row<0||proposed.row>=(NSInteger)[self.groups[0] count])return source;
    NSDictionary *row=[self row:proposed];
    // Scene headings are valid drop targets (insert at the start of that scene).
    // An act heading redirects to its first scene heading rather than creating an ambiguous scene.
    if([row[@"kind"] isEqual:@"act"]){
        NSInteger next=proposed.row+1;
        if(next<(NSInteger)[self.groups[0] count]&&[self.groups[0][next][@"kind"] isEqual:@"scene"])return [NSIndexPath indexPathForRow:next inSection:0];
        return source;
    }
    return proposed;
}
- (void)tableView:(UITableView *)t moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to{
    if([from isEqual:to])return;
    if(!self.reordering||from.section!=0||to.section!=0||from.row<0||to.row<0||from.row>=(NSInteger)[self.groups[0] count]||to.row>=(NSInteger)[self.groups[0] count]||![self isCue:from]){dispatch_async(dispatch_get_main_queue(),^{[self refresh];});return;}
    NSDictionary *destination=[self row:to];BOOL header=![destination[@"kind"] isEqual:@"cue"];
    NSInteger a=[self global:from],b=[destination[@"index"] integerValue],old=[self.sheet[@"position"] integerValue];
    NSMutableDictionary *cue=self.cues[a];NSDictionary *target=self.cues[b];NSInteger act=Act(target);id scene=Scene(target);BOOL sectionChanged=!SameSection(cue,target);
    NSDictionary *before=EditSnapshot(self.sheet);id current=old>=0&&old<(NSInteger)self.cues.count?self.cues[old]:nil;
    [self.cues removeObjectAtIndex:a];
    // UIKit provides the final row index. For ordinary cue targets moving down inserts after the target;
    // moving up inserts before it. For a header always insert before its first cue.
    NSInteger insert=b-(header&&a<b?1:0);insert=MAX(0,MIN(insert,(NSInteger)self.cues.count));
    cue[@"act"]=@(act);cue[@"scene"]=scene;[self.cues insertObject:cue atIndex:insert];
    self.sheet[@"position"]=@(current?[self.cues indexOfObjectIdenticalTo:current]:self.cues.count);
    NSDictionary *after=EditSnapshot(self.sheet);
    if(before&&after&&![before isEqual:after]){[self.sheet removeObjectForKey:@"actBreak"];InvalidateProgressEpoch(self.sheet);}
    if(before&&after&&![before isEqual:after])PushHistory(SheetScope(self.sheet),@{@"before":before,@"after":after,@"title":sectionChanged?@"Move cue to scene":@"Reorder cue",@"time":@([[NSDate date] timeIntervalSince1970]),@"moveFrom":@(a),@"moveTo":@(insert)});
    if(sectionChanged){[self.closedActs removeObject:[self actKey:cue]];[self.closedScenes removeObject:[self sceneKey:cue]];[self saveFolds];}
    [[CSStore shared] save];
    // Do not change UITableView's data-source row count inside its native move callback.
    // A source scene/act can disappear when its final cue moves; refresh after the move completes.
    dispatch_async(dispatch_get_main_queue(),^{[self refresh];});
}
- (void)confirmDeleteCue:(id)cue{
    [self closeOpenSwipe:NO];
    if(!cue||[self.cues indexOfObjectIdenticalTo:cue]==NSNotFound||self.presentedViewController||self.navigationController.topViewController!=self)return;
    Confirm(self,@"Delete cue?",@"Remaining cues will be renumbered. If you remove the current cue, the next cue becomes current.",^{
        NSUInteger at=[self.cues indexOfObjectIdenticalTo:cue];if(at==NSNotFound)return;
        NSDictionary *before=EditSnapshot(self.sheet);NSInteger old=[self.sheet[@"position"] integerValue];[self.cues removeObjectAtIndex:at];self.sheet[@"position"]=@(MIN((NSInteger)self.cues.count,MAX(0,old-(at<(NSUInteger)old?1:0))));RecordEdit(self.sheet,before,@"Delete cue");[[CSStore shared] save];[self refresh];
    });
}
@end


static NSDictionary *WireShow(NSDictionary *sheet){
    NSMutableArray *cues=[NSMutableArray array];
    for(NSDictionary *cue in sheet[@"cues"]){[cues addObject:NormalizeCue(cue,2)];}
    NSMutableDictionary *d=[@{@"name":Str(sheet[@"name"]),@"showType":Str(sheet[@"showType"]),@"showYear":Str(sheet[@"showYear"]),@"positionType":PositionType(sheet),@"quantity":@(PositionCount(sheet)),@"cues":cues} mutableCopy];
    d[@"sceneNames"]=sheet[@"sceneNames"]?:@{};d[@"scenePlan"]=ScenePlan(sheet);d[@"actCount"]=@(ActCount(sheet));d[@"liveSync"]=@([sheet[@"liveSync"] boolValue]);d[@"crew"]=sheet[@"crew"]?:@{};
    if([sheet[@"createdAt"] isKindOfClass:[NSDate class]])d[@"createdAt"]=@((long long)[sheet[@"createdAt"] timeIntervalSince1970]);
    return d;
}
static BOOL WireString(id value,NSUInteger max){return [value isKindOfClass:[NSString class]]&&[value length]<=max;}
static BOOL WireInt(id value,NSInteger low,NSInteger high){return [value isKindOfClass:[NSNumber class]]&&[value doubleValue]==[value integerValue]&&[value integerValue]>=low&&[value integerValue]<=high;}
static BOOL ValidID(id value){return WireString(value,36)&&[value length]==36&&[[NSUUID alloc] initWithUUIDString:value]!=nil;}
static BOOL ValidCrew(id crew){if(![crew isKindOfClass:[NSDictionary class]]||[crew count]>MaxPositions)return NO;for(id key in crew){if(!WireString(key,2)||[key integerValue]<1||[key integerValue]>MaxPositions||![key isEqual:PositionKey([key integerValue])])return NO;id slot=crew[key];if(![slot isKindOfClass:[NSDictionary class]]||!WireString(slot[@"name"],128)||!Clean(slot[@"name"]).length||!WireString(slot[@"person"],128))return NO;id defs=slot[@"fields"];if(![defs isKindOfClass:[NSDictionary class]]||[defs count]>8)return NO;for(id field in defs){if(!WireString(field,64)||![field length])return NO;id choices=defs[field];if(![choices isKindOfClass:[NSArray class]]||![choices count]||[choices count]>20)return NO;for(id choice in choices)if(!WireString(choice,128)||![choice length])return NO;}id defaults=slot[@"defaults"];if(defaults){if(![defaults isKindOfClass:[NSDictionary class]]||[defaults count]>8)return NO;for(id field in defaults){if(!WireString(field,64)||!WireString(defaults[field],128)||![defs[field] containsObject:defaults[field]])return NO;}}}return YES;}
static BOOL ValidVariables(id v){if(![v isKindOfClass:[NSDictionary class]]||[v count]>64)return NO;for(id k in v)if(!WireString(k,64)||!WireString(v[k],128)||![k length]||![v[k] length])return NO;return YES;}
static BOOL ValidWireShow(id value){
    if(![value isKindOfClass:[NSDictionary class]])return NO;NSDictionary *s=value;
    if(!WireString(s[@"name"],512)||!Clean(s[@"name"]).length||!WireString(s[@"positionType"],128)||!Clean(s[@"positionType"]).length||!WireString(s[@"showType"],512)||!WireString(s[@"showYear"],16)||!WireInt(s[@"quantity"],1,MaxPositions))return NO;
    if(s[@"crew"]&&!ValidCrew(s[@"crew"]))return NO;
    if(s[@"createdAt"]&&(![s[@"createdAt"] isKindOfClass:[NSNumber class]]||[s[@"createdAt"] doubleValue]<0||[s[@"createdAt"] doubleValue]>253402300799.0))return NO;
    if(s[@"sceneNames"]){NSDictionary *names=s[@"sceneNames"];if(![names isKindOfClass:[NSDictionary class]]||names.count>5000)return NO;for(id key in names){if(!WireString(key,20)||!WireString(names[key],512))return NO;NSArray *parts=[key componentsSeparatedByString:@"/"];if(parts.count!=2)return NO;NSInteger a=[parts[0] integerValue];id scene=ParseScene(parts[1]);if(a<1||a>999||!scene||![key isEqual:[NSString stringWithFormat:@"%ld/%@",(long)a,SceneText(scene)]])return NO;}}
    if(s[@"scenePlan"]){NSArray *plan=s[@"scenePlan"];if(![plan isKindOfClass:[NSArray class]]||plan.count>5000)return NO;NSMutableSet *keys=[NSMutableSet set];for(id item in plan){if(![item isKindOfClass:[NSDictionary class]]||!WireInt(item[@"act"],1,999)||!ValidSceneValue(item[@"scene"])||[keys containsObject:SceneKey(item)])return NO;[keys addObject:SceneKey(item)];}}
    NSArray *cues=s[@"cues"];if(![cues isKindOfClass:[NSArray class]]||cues.count>5000)return NO;
    NSDictionary *last=nil;
    for(id item in cues){if(![item isKindOfClass:[NSDictionary class]])return NO;NSDictionary *c=item;
        if(!WireInt(c[@"act"],1,999)||!ValidSceneValue(c[@"scene"])||!WireString(c[@"trigger"],8192)||(last&&CompareSection(last,c)>0))return NO;
        if(c[@"entrance"]&&(!WireString(c[@"entrance"],32)||CSEntranceIndex([c[@"entrance"] UTF8String])<=0))return NO;
        NSDictionary *p=c[@"positions"];if(![p isKindOfClass:[NSDictionary class]]||p.count>MaxPositions)return NO;
        for(id key in p){if(!WireString(key,2)||[key integerValue]<1||[key integerValue]>MaxPositions||![key isEqual:PositionKey([key integerValue])])return NO;id v=p[key];if(![v isKindOfClass:[NSDictionary class]]||!WireString(v[@"action"],8192)||!WireString(v[@"notes"],8192)||(v[@"assigned"]&&!WireInt(v[@"assigned"],0,1))||(v[@"values"]&&!ValidVariables(v[@"values"])))return NO;}last=c;
    }if(s[@"actCount"]&&(!WireInt(s[@"actCount"],1,999)||[s[@"actCount"] integerValue]<RequiredActs(s)))return NO;if(s[@"liveSync"]&&!WireInt(s[@"liveSync"],0,1))return NO;return YES;
}
static BOOL ValidRecord(id r){return [r isKindOfClass:[NSDictionary class]]&&ValidID(r[@"id"])&&WireInt(r[@"revision"],1,INT32_MAX)&&ValidWireShow(r[@"show"]);}
static NSMutableDictionary *LocalSheet(NSString *identifier){
    for(NSMutableDictionary *s in [CSStore shared].sheets)if([s[@"syncID"] isEqual:identifier])return s;return nil;
}
static NSDictionary *CanonicalWire(NSDictionary *wire){if(![wire isKindOfClass:[NSDictionary class]])return nil;NSMutableDictionary *canonical=[wire mutableCopy];if(!canonical[@"sceneNames"])canonical[@"sceneNames"]=@{};canonical[@"scenePlan"]=ScenePlan(canonical);canonical[@"actCount"]=@(ActCount(canonical));canonical[@"liveSync"]=@([wire[@"liveSync"] boolValue]);if(!canonical[@"crew"])canonical[@"crew"]=@{};return canonical;}
static BOOL DirtySheet(NSDictionary *sheet){return ![CanonicalWire(sheet[@"syncBaseline"]) isEqual:WireShow(sheet)];}
static BOOL LinkedSheet(NSDictionary *sheet,NSString *server){return [sheet[@"syncServer"] isEqual:server]&&[sheet[@"syncRevision"] integerValue]>0;}
static NSInteger RemoteResumePosition(NSDictionary *local,NSDictionary *record){
    if(!local)return 0;NSArray *old=local[@"cues"],*next=record[@"show"][@"cues"];NSInteger p=MAX(0,MIN([local[@"position"] integerValue],(NSInteger)old.count));
    if([old isEqual:next])return p;
    if(p==0)return 0;
    if(p==(NSInteger)old.count)return -1;
    NSDictionary *current=old[p];NSInteger found=-1,oldMatches=0;
    for(NSDictionary *c in old)if([c isEqual:current])oldMatches++;
    if(oldMatches!=1)return -1;
    for(NSInteger i=0;i<(NSInteger)next.count;i++)if([next[i] isEqual:current]){if(found>=0)return -1;found=i;}
    return found;
}
static void ApplyRecord(NSDictionary *record,NSString *server,NSMutableDictionary *local,BOOL preserveCopy){
    NSDictionary *wire=record[@"show"];BOOL existing=local!=nil;NSDictionary *before=existing?EditSnapshot(local):nil;NSInteger resume=RemoteResumePosition(local,record);if(existing&&resume<0)resume=MIN([local[@"position"] integerValue],(NSInteger)[wire[@"cues"] count]);
    if(preserveCopy&&existing){NSMutableDictionary *copy=[local mutableCopy];copy[@"name"]=[Str(local[@"name"]) stringByAppendingString:@" (local copy)"];copy[@"syncID"]=[[NSUUID UUID] UUIDString].lowercaseString;InvalidateProgressEpoch(copy);[copy removeObjectForKey:@"syncServer"];[copy removeObjectForKey:@"syncRevision"];[copy removeObjectForKey:@"syncBaseline"];
        NSMutableArray *cues=[NSMutableArray array];for(NSDictionary *c in local[@"cues"])[cues addObject:NormalizeCue(c,2)];copy[@"cues"]=cues;[[CSStore shared].sheets addObject:copy];}
    if(!local)local=NewSheet(wire[@"name"]);
    for(NSString *key in @[@"name",@"showType",@"showYear",@"positionType",@"quantity"])local[key]=wire[key];
    if(wire[@"sceneNames"])local[@"sceneNames"]=[wire[@"sceneNames"] mutableCopy];if(wire[@"crew"])local[@"crew"]=CopyTree(wire[@"crew"],YES);else [local removeObjectForKey:@"crew"];
    if(wire[@"createdAt"])local[@"createdAt"]=[NSDate dateWithTimeIntervalSince1970:[wire[@"createdAt"] doubleValue]];else [local removeObjectForKey:@"createdAt"];
    NSMutableArray *cues=[NSMutableArray array];for(NSDictionary *c in wire[@"cues"])[cues addObject:NormalizeCue(c,2)];local[@"cues"]=cues;if(wire[@"scenePlan"])local[@"scenePlan"]=wire[@"scenePlan"];local[@"scenePlan"]=ScenePlan(local);if(wire[@"actCount"])local[@"actCount"]=wire[@"actCount"];else if(!existing)local[@"actCount"]=@(RequiredActs(local));local[@"actCount"]=@(ActCount(local));if(wire[@"liveSync"])local[@"liveSync"]=@([wire[@"liveSync"] boolValue]);
    local[@"syncID"]=record[@"id"];local[@"syncServer"]=server;local[@"syncRevision"]=record[@"revision"];local[@"syncBaseline"]=wire;local[@"mySpot"]=@(SelectedPosition(local));
    // Retain a verified current cue; manual downloads can explicitly reset ambiguous progress.
    if(existing&&![before[@"cues"] isEqual:local[@"cues"]]){[local removeObjectForKey:@"actBreak"];InvalidateProgressEpoch(local);}local[@"position"]=@(MAX(0,resume));
    SaveProgress(local);if(!existing){[[CSStore shared].sheets addObject:local];RecordMembership(local,[CSStore shared].sheets.count-1,YES,@"Import show");}else if(![before isEqual:EditSnapshot(local)])ClearSheetHistory(local);[[CSStore shared] save];
}
static void MarkPublished(NSMutableDictionary *sheet,NSDictionary *record,NSString *server){
    sheet[@"syncServer"]=server;sheet[@"syncRevision"]=record[@"revision"];sheet[@"syncBaseline"]=record[@"show"];[[CSStore shared] save];
}
static BOOL PrivateAddress(NSString *host){
    struct in_addr address;if(inet_pton(AF_INET,host.UTF8String,&address)!=1)return NO;uint32_t n=ntohl(address.s_addr);
    return (n>>24)==10||(n>>20)==0xac1||(n>>16)==0xc0a8||(n>>16)==0xa9fe;
}
static NSURL *CompanionURL(NSString *address){
    NSString *s=Clean(address);if(![s hasPrefix:@"http://"])s=[@"http://" stringByAppendingString:s];
    NSURLComponents *c=[NSURLComponents componentsWithString:s];
    if(!c||![c.scheme isEqual:@"http"]||!PrivateAddress(c.host?:@"")||c.user||c.password||c.query||c.fragment||(c.path.length&&![c.path isEqual:@"/"]))return nil;
    if(!c.port)c.port=@8765;if(c.port.integerValue<1||c.port.integerValue>65535)return nil;c.path=@"";return c.URL;
}
static NSString *PairAddress(void){return [[NSUserDefaults standardUserDefaults] stringForKey:@"CueSheet.Companion.address"]?:@"";}
static NSString *PairToken(void){return [[NSUserDefaults standardUserDefaults] stringForKey:@"CueSheet.Companion.token"]?:@"";}

@interface CSNoRedirect : NSObject <NSURLSessionTaskDelegate>
@end
@implementation CSNoRedirect
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler{completionHandler(nil);}
@end
static void CompanionRequest(NSString *method,NSDictionary *body,void (^done)(NSDictionary *,NSString *)){
    NSURL *base=CompanionURL(PairAddress());NSString *token=PairToken();
    if(!base||!token.length){done(nil,@"Enter your laptop address and pairing key first.");return;}
    NSMutableURLRequest *r=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:@"/api/shows" relativeToURL:base] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:8];
    r.HTTPMethod=method;[r setValue:token forHTTPHeaderField:@"X-CueSheet-Key"];[r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    if(body){NSError *error=nil;r.HTTPBody=[NSJSONSerialization dataWithJSONObject:body options:0 error:&error];if(error){done(nil,@"Could not encode show.");return;}[r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];}
    NSURLSessionConfiguration *cfg=[NSURLSessionConfiguration ephemeralSessionConfiguration];cfg.timeoutIntervalForRequest=8;cfg.timeoutIntervalForResource=12;cfg.HTTPShouldSetCookies=NO;cfg.URLCache=nil;
    NSURLSession *session=[NSURLSession sessionWithConfiguration:cfg delegate:[CSNoRedirect new] delegateQueue:nil];
    NSURLSessionDataTask *task=[session dataTaskWithRequest:r completionHandler:^(NSData *data,NSURLResponse *response,NSError *error){
        NSString *failure=nil;NSDictionary *result=nil;NSInteger status=[(NSHTTPURLResponse *)response statusCode];
        if(error)failure=@"Cannot reach the companion. Check Wi-Fi, the laptop address and firewall.";
        else if(status==401||status==403)failure=@"Pairing key rejected.";
        else if(status==409)failure=@"Shared revision changed or the linked show is missing. Local edits retained; try Sync now again.";
        else if(status!=200||data.length>8*1024*1024)failure=@"Companion returned an invalid response.";
        else{ id json=[NSJSONSerialization JSONObjectWithData:data options:0 error:nil];if([json isKindOfClass:[NSDictionary class]]&&ValidID(json[@"serverId"]))result=json;else failure=@"Invalid companion data."; }
        [session finishTasksAndInvalidate];dispatch_async(dispatch_get_main_queue(),^{done(result,failure);});
    }];[task resume];
}
static NSArray *ValidatedRecords(NSDictionary *response){
    NSArray *records=response[@"shows"];if(![records isKindOfClass:[NSArray class]]||records.count>500)return nil;
    NSMutableSet *ids=[NSMutableSet set];for(id r in records){if(!ValidRecord(r)||[ids containsObject:r[@"id"]])return nil;[ids addObject:r[@"id"]];}return records;
}

static NSDictionary *DecodePairing(NSString *input){
    NSString *code=Clean(input);if(![code hasPrefix:@"CS1-"]||code.length!=34)return nil;
    NSString *encoded=[[code substringFromIndex:4] stringByReplacingOccurrencesOfString:@"-" withString:@"+"];encoded=[encoded stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    NSData *data=[[NSData alloc] initWithBase64EncodedString:[encoded stringByAppendingString:@"=="] options:0];
    if(data.length!=22)return nil;const unsigned char *b=data.bytes;
    NSString *host=[NSString stringWithFormat:@"%u.%u.%u.%u",b[0],b[1],b[2],b[3]];NSUInteger port=((NSUInteger)b[4]<<8)|b[5];
    if(!PrivateAddress(host)||!port)return nil;
    NSMutableString *key=[NSMutableString string];for(NSUInteger i=6;i<22;i++)[key appendFormat:@"%02x",b[i]];
    return @{@"address":[NSString stringWithFormat:@"%@:%lu",host,(unsigned long)port],@"key":key};
}
@interface CSPairScanner : UIViewController <AVCaptureMetadataOutputObjectsDelegate>
@property(nonatomic,strong) AVCaptureSession *capture;
@property(nonatomic,strong) AVCaptureVideoPreviewLayer *preview;
@property(nonatomic,strong) UILabel *hint;
@property(nonatomic,copy) void (^selected)(NSString *);
@property(nonatomic,assign) BOOL finished;
@end
@implementation CSPairScanner
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"Scan pairing QR";self.view.backgroundColor=[UIColor blackColor];
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(close)];
    self.hint=[UILabel new];self.hint.text=@"Point the rear camera at the QR code on your laptop.";self.hint.textColor=[UIColor whiteColor];self.hint.backgroundColor=[UIColor colorWithWhite:0 alpha:.7];self.hint.numberOfLines=0;self.hint.textAlignment=NSTextAlignmentCenter;[self.view addSubview:self.hint];
    AVAuthorizationStatus status=[AVCaptureDevice authorizationStatusForMediaType:AVMediaTypeVideo];
    if(status==AVAuthorizationStatusAuthorized)[self configure];
    else if(status==AVAuthorizationStatusNotDetermined){__weak CSPairScanner *weakSelf=self;[AVCaptureDevice requestAccessForMediaType:AVMediaTypeVideo completionHandler:^(BOOL granted){dispatch_async(dispatch_get_main_queue(),^{CSPairScanner *s=weakSelf;if(!s||s.finished)return;if(granted)[s configure];else s.hint.text=@"Camera access denied. Cancel and enter the pairing code instead.";});}];}
    else self.hint.text=@"Camera unavailable. Cancel and enter the pairing code instead.";
}
- (void)configure{
    AVCaptureDevice *device=[AVCaptureDevice defaultDeviceWithMediaType:AVMediaTypeVideo];NSError *error=nil;AVCaptureDeviceInput *input=device?[AVCaptureDeviceInput deviceInputWithDevice:device error:&error]:nil;
    self.capture=[AVCaptureSession new];AVCaptureMetadataOutput *output=[AVCaptureMetadataOutput new];
    if(!input||![self.capture canAddInput:input]||![self.capture canAddOutput:output]){self.hint.text=@"Camera unavailable. Cancel and enter the pairing code instead.";return;}
    [self.capture addInput:input];[self.capture addOutput:output];
    if(![output.availableMetadataObjectTypes containsObject:AVMetadataObjectTypeQRCode]){self.hint.text=@"QR scanning unavailable. Enter the pairing code instead.";return;}
    [output setMetadataObjectsDelegate:self queue:dispatch_get_main_queue()];output.metadataObjectTypes=@[AVMetadataObjectTypeQRCode];
    self.preview=[AVCaptureVideoPreviewLayer layerWithSession:self.capture];self.preview.videoGravity=AVLayerVideoGravityResizeAspectFill;[self.view.layer insertSublayer:self.preview atIndex:0];[self.view setNeedsLayout];[self.capture startRunning];
}
- (void)viewDidLayoutSubviews{[super viewDidLayoutSubviews];self.preview.frame=self.view.bounds;
    AVCaptureConnection *c=self.preview.connection;if(c.isVideoOrientationSupported){UIInterfaceOrientation o=[UIApplication sharedApplication].statusBarOrientation;switch(o){case UIInterfaceOrientationLandscapeLeft:c.videoOrientation=AVCaptureVideoOrientationLandscapeLeft;break;case UIInterfaceOrientationLandscapeRight:c.videoOrientation=AVCaptureVideoOrientationLandscapeRight;break;case UIInterfaceOrientationPortraitUpsideDown:c.videoOrientation=AVCaptureVideoOrientationPortraitUpsideDown;break;default:c.videoOrientation=AVCaptureVideoOrientationPortrait;break;}}
    CGFloat top=self.topLayoutGuide.length;self.hint.frame=CGRectMake(16,top+16,self.view.bounds.size.width-32,74);}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];[self.capture stopRunning];}
- (void)close{self.finished=YES;[self.capture stopRunning];[self dismissViewControllerAnimated:YES completion:nil];}
- (void)captureOutput:(AVCaptureOutput *)output didOutputMetadataObjects:(NSArray *)objects fromConnection:(AVCaptureConnection *)connection{
    if(self.finished)return;for(AVMetadataMachineReadableCodeObject *obj in objects){if(![obj isKindOfClass:[AVMetadataMachineReadableCodeObject class]])continue;NSString *code=obj.stringValue;if(!DecodePairing(code)){self.hint.text=@"Not a CueSheet pairing code. Try the QR shown on your laptop.";continue;}
        self.finished=YES;[self.capture stopRunning];void (^selected)(NSString *)=self.selected;[self dismissViewControllerAnimated:YES completion:^{if(selected)selected(code);}];return;}
}
@end

// Protocol 2 coordinator: one in-flight request, no mutation during a cue form or performance.
// All content mutations happen on the main queue and only on safe list screens.
static NSArray *SyncRecords;
static NSString *SyncServer,*SyncMessage;
static BOOL SyncBusy;
static NSMutableDictionary *SyncBlocked;
static NSString * const SyncNotice=@"CueSheet.SyncChanged";
static UIViewController *SyncScreen(void){
    if([UIApplication sharedApplication].applicationState!=UIApplicationStateActive)return nil;
    UIViewController *root=[UIApplication sharedApplication].keyWindow.rootViewController;
    if(![root isKindOfClass:[UINavigationController class]]||root.presentedViewController)return nil;
    UIViewController *v=((UINavigationController *)root).topViewController;if(v.presentedViewController||v.isBeingDismissed||v.isMovingFromParentViewController)return nil;
    if([v isKindOfClass:[CSCues class]]){CSCues *c=(CSCues *)v;if(c.reordering||(c.openSwipe&&c.openSwipe.reveal>0))return nil;return v;}
    if([v isKindOfClass:[CSSceneManager class]])return v;
    if([v isKindOfClass:NSClassFromString(@"CSLibrary")]||[v isKindOfClass:NSClassFromString(@"CSCompanion")]){if([v isKindOfClass:[UITableViewController class]]&&((UITableViewController *)v).isEditing)return nil;return v;}
    return nil;
}
static void SyncChanged(BOOL content){
    [[NSNotificationCenter defaultCenter] postNotificationName:SyncNotice object:nil];
    UIViewController *v=SyncScreen();if(content&&[v respondsToSelector:@selector(refresh)])[(id)v refresh];else if(content&&[v isKindOfClass:[CSSceneManager class]])[(CSSceneManager *)v reloadScenes];
}
static NSDictionary *SyncRemote(NSString *identifier){for(NSDictionary *r in SyncRecords)if([r[@"id"] isEqual:identifier])return r;return nil;}
static NSArray *SyncIDs(void){
    NSMutableOrderedSet *ids=[NSMutableOrderedSet orderedSet];for(NSDictionary *s in [CSStore shared].sheets)if(s[@"syncID"])[ids addObject:s[@"syncID"]];for(NSDictionary *r in SyncRecords)if(r[@"id"])[ids addObject:r[@"id"]];return ids.array;
}
static NSString *ConflictText(id value){
    if(!value||value==[NSNull null])return @"Deleted / not present";
    if([value isKindOfClass:[NSString class]])return value;
    if([value isKindOfClass:[NSDictionary class]]&&[value[@"cues"] isKindOfClass:[NSArray class]]){
        NSMutableString *out=[NSMutableString string];NSString *name=Str(value[@"name"]);if(name.length)[out appendFormat:@"%@\n\n",name];
        NSUInteger i=0;for(NSDictionary *cue in value[@"cues"]){[out appendFormat:@"Cue %lu · %@\n%@\n",(unsigned long)++i,SectionName(cue),Str(cue[@"trigger"])];if(EntranceIndex(cue))[out appendFormat:@"Entrance: %@\n",EntranceLabel(cue)];NSDictionary *positions=cue[@"positions"];for(NSString *key in [[positions allKeys] sortedArrayUsingSelector:@selector(compare:)]){NSDictionary *p=positions[key];[out appendFormat:@"Position %@: %@\n%@\n",key,Str(p[@"action"]),Str(p[@"notes"])];}[out appendString:@"\n"];}if(!i)[out appendString:@"No cues.\n"];
        // Include full structured content so names, plan and metadata differences are visible.
        NSData *json=[NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingPrettyPrinted error:nil];NSString *details=json?[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding]:@"";[out appendFormat:@"\nDetails\n%@",details?:@""];return out;
    }
    if([NSJSONSerialization isValidJSONObject:value]){NSData *data=[NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingPrettyPrinted error:nil];if(data)return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];}
    return [value description];
}
@interface CSSyncReview : UIViewController
@property(nonatomic,strong) NSArray *conflicts;
@property(nonatomic,strong) NSMutableDictionary *choices;
@property(nonatomic,assign) NSUInteger index;
@property(nonatomic,strong) UILabel *heading,*localLabel,*remoteLabel;
@property(nonatomic,strong) UITextView *localText,*remoteText;
@property(nonatomic,strong) UIButton *localButton,*remoteButton;
@property(nonatomic,copy) void (^finished)(NSDictionary *);
@end
@implementation CSSyncReview
- (UILabel *)label:(NSString *)text{UILabel *l=[UILabel new];l.text=text;l.textColor=Ink();l.font=[UIFont boldSystemFontOfSize:16];l.numberOfLines=2;[self.view addSubview:l];return l;}
- (UITextView *)textPanel{UITextView *v=[UITextView new];ThemeNotes(v);v.editable=NO;v.font=[UIFont systemFontOfSize:15];[self.view addSubview:v];return v;}
- (UIButton *)button:(NSString *)title action:(SEL)sel{UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:title forState:UIControlStateNormal];ThemeButton(b,YES);[b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];[self.view addSubview:b];return b;}
- (void)viewDidLoad{[super viewDidLoad];self.title=@"Resolve sync conflicts";self.view.backgroundColor=Canvas();self.choices=[NSMutableDictionary dictionary];self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Later" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];self.heading=[self label:@""];self.localLabel=[self label:@"IPAD VERSION"];self.remoteLabel=[self label:@"COMPANION VERSION"];self.localText=[self textPanel];self.remoteText=[self textPanel];self.localButton=[self button:@"Keep iPad" action:@selector(keepLocal)];self.remoteButton=[self button:@"Keep companion" action:@selector(keepRemote)];[self render];}
- (void)viewDidLayoutSubviews{[super viewDidLayoutSubviews];CGFloat w=self.view.bounds.size.width,h=self.view.bounds.size.height,top=self.topLayoutGuide.length+CSPad,bottom=self.bottomLayoutGuide.length+CSPad,width=MAX(1,w-2*CSPad),cw=CSColumn(width,2,CSGap),y=top+64,buttonY=h-bottom-CSControlHeight,th=MAX(1,buttonY-y-24-CSGap);self.heading.frame=CGRectMake(CSPad,top,width,56);self.localLabel.frame=CGRectMake(CSPad,y,cw,24);self.remoteLabel.frame=CGRectMake(CSPad+cw+CSGap,y,cw,24);self.localText.frame=CGRectMake(CSPad,y+24,cw,th);self.remoteText.frame=CGRectMake(CSPad+cw+CSGap,y+24,cw,th);self.localButton.frame=CGRectMake(CSPad,buttonY,cw,CSControlHeight);self.remoteButton.frame=CGRectMake(CSPad+cw+CSGap,buttonY,cw,CSControlHeight);}
- (void)render{NSDictionary *c=self.conflicts[self.index];self.heading.text=[NSString stringWithFormat:@"%@\nConflict %lu of %lu · Other edits will merge",c[@"title"],(unsigned long)self.index+1,(unsigned long)self.conflicts.count];self.localText.text=ConflictText(c[@"local"]);self.remoteText.text=ConflictText(c[@"remote"]);[self.localText setContentOffset:CGPointZero animated:NO];[self.remoteText setContentOffset:CGPointZero animated:NO];}
- (void)finish:(NSDictionary *)choices{void (^done)(NSDictionary *)=self.finished;[self dismissViewControllerAnimated:YES completion:^{if(done)done(choices);}];}
- (void)cancel{[self finish:nil];}
- (void)choose:(NSString *)side{self.choices[self.conflicts[self.index][@"key"]]=side;if(++self.index==self.conflicts.count)[self finish:[self.choices copy]];else [self render];}
- (void)keepLocal{[self choose:@"local"];}
- (void)keepRemote{[self choose:@"remote"];}
@end
static void SyncComplete(NSString *message,BOOL changed){SyncBusy=NO;SyncMessage=message;SyncChanged(changed);}
static void SyncSend(NSString *identifier,NSDictionary *remote,NSDictionary *sent,NSDictionary *base,NSDictionary *choices);
static void SyncSend(NSString *identifier,NSDictionary *remote,NSDictionary *sent,NSDictionary *base,NSDictionary *choices){
    NSString *server=[SyncServer copy],*address=PairAddress(),*token=PairToken();NSMutableDictionary *request=[@{@"merge":@YES,@"id":identifier,@"expectedRevision":remote[@"revision"]?:@0,@"show":sent,@"serverId":server,@"choices":choices?:@{}} mutableCopy];if(base)request[@"base"]=base;
    SyncBusy=YES;SyncMessage=@"Synchronising…";SyncChanged(NO);
    CompanionRequest(@"POST",request,^(NSDictionary *response,NSString *error){
        if(![address isEqual:PairAddress()]||![token isEqual:PairToken()]){SyncComplete(@"Connection changed · local edits retained",NO);return;}
        NSDictionary *record=response[@"record"];if(error||!ValidRecord(record)||![response[@"serverId"] isEqual:server]||![record[@"id"] isEqual:identifier]){SyncComplete(error?:@"Invalid sync response",NO);return;}
        NSMutableArray *records=[SyncRecords mutableCopy]?:[NSMutableArray array];NSUInteger at=[records indexOfObjectPassingTest:^BOOL(id r,NSUInteger idx,BOOL *stop){return [r[@"id"] isEqual:identifier];}];if(at==NSNotFound)[records addObject:record];else records[at]=record;SyncRecords=records;
        NSMutableDictionary *sheet=LocalSheet(identifier);if(!sheet){SyncComplete(@"Local show removed while syncing",NO);return;}
        NSArray *conflicts=response[@"conflicts"];
        if([conflicts isKindOfClass:[NSArray class]]&&conflicts.count){
            for(id c in conflicts){if(![c isKindOfClass:[NSDictionary class]]||!WireString(c[@"key"],128)||!WireString(c[@"title"],512)){SyncComplete(@"Invalid conflict details",NO);return;}}
            if(!SyncBlocked)SyncBlocked=[NSMutableDictionary dictionary];SyncBlocked[identifier]=@{@"revision":record[@"revision"],@"show":sent};
            UIViewController *screen=SyncScreen();if(!screen||![WireShow(sheet) isEqual:sent]){SyncComplete(@"Conflict · open Sync to review",NO);return;}
            CSSyncReview *review=[CSSyncReview new];review.conflicts=conflicts;review.finished=^(NSDictionary *selected){if(!selected){SyncComplete(@"Conflict awaiting review",NO);return;}NSMutableDictionary *current=LocalSheet(identifier);if(!current||![WireShow(current) isEqual:sent]||![server isEqual:SyncServer]||![address isEqual:PairAddress()]||![token isEqual:PairToken()]){SyncComplete(@"Local edits or connection changed · sync again",NO);return;}SyncSend(identifier,record,sent,base,selected);};UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:review];nav.modalPresentationStyle=UIModalPresentationFormSheet;ApplyChrome(nav);[screen presentViewController:nav animated:YES completion:nil];return;
        }
        [SyncBlocked removeObjectForKey:identifier];
        NSDictionary *current=WireShow(sheet),*received=CanonicalWire(record[@"show"]);BOOL unchanged=[current isEqual:sent];
        if([received isEqual:current]){MarkPublished(sheet,record,server);SyncComplete(@"Up to date",YES);return;}
        if(unchanged&&SyncScreen()){ApplyRecord(record,server,sheet,NO);SyncComplete(@"Merged and synced",YES);return;}
        // The outgoing snapshot was committed, but new local work or an editor is active.
        // Keep the outgoing snapshot as the merge ancestor; don't replace the current local show.
        sheet[@"syncServer"]=server;sheet[@"syncRevision"]=record[@"revision"];sheet[@"syncBaseline"]=sent;[[CSStore shared] save];SyncComplete(@"Remote changes pending · local edits retained",NO);
    });
}
static BOOL SyncEligible(NSString *identifier,BOOL manual){
    NSDictionary *remote=SyncRemote(identifier);NSMutableDictionary *local=LocalSheet(identifier);
    if(local&&local[@"syncServer"]&&![local[@"syncServer"] isEqual:SyncServer])return NO;
    if(!manual){
        if(![local[@"liveSync"] boolValue]&&![remote[@"show"][@"liveSync"] boolValue]&&![local[@"syncBaseline"][@"liveSync"] boolValue])return NO;
        NSDictionary *blocked=SyncBlocked[identifier];if(blocked&&[blocked[@"revision"] isEqual:remote[@"revision"]]&&[blocked[@"show"] isEqual:WireShow(local)])return NO;
        if(local&&remote&&LinkedSheet(local,SyncServer)&&[local[@"syncRevision"] isEqual:remote[@"revision"]]&&[WireShow(local) isEqual:CanonicalWire(remote[@"show"])])return NO;
    }
    return local||remote;
}
static void SyncOne(NSString *identifier,BOOL manual){
    if(!SyncEligible(identifier,manual)){SyncComplete(@"Nothing to sync or show linked to another companion",NO);return;}
    NSDictionary *remote=SyncRemote(identifier);NSMutableDictionary *local=LocalSheet(identifier);
    if(!local){ApplyRecord(remote,SyncServer,nil,NO);SyncComplete(@"Show downloaded",YES);return;}
    NSDictionary *sent=CopyTree(WireShow(local),NO);if(!ValidWireShow(sent)){SyncComplete(@"Complete valid show settings before syncing",NO);return;}
    NSDictionary *base=LinkedSheet(local,SyncServer)?CanonicalWire(local[@"syncBaseline"]):nil;
    if(remote&&[sent isEqual:CanonicalWire(remote[@"show"])]){MarkPublished(local,remote,SyncServer);SyncComplete(@"Up to date",YES);return;}
    if(!remote&&base){SyncComplete(@"Linked show missing on companion · local copy retained",NO);return;}
    SyncSend(identifier,remote,sent,base,nil);
}
static NSUInteger SyncCursor;
static NSString *SyncManualID;
static void SyncRefresh(NSString *manualID,BOOL automatic){
    if(manualID)SyncManualID=[manualID copy];if(SyncBusy||!SyncScreen()||!PairToken().length)return;
    NSString *requested=[SyncManualID copy];
    SyncBusy=YES;NSString *address=PairAddress(),*token=PairToken();if(!automatic){SyncMessage=@"Connecting…";SyncChanged(NO);}
    CompanionRequest(@"GET",nil,^(NSDictionary *response,NSString *error){
        if(![address isEqual:PairAddress()]||![token isEqual:PairToken()]){SyncComplete(@"Connection changed",NO);return;}
        NSArray *records=ValidatedRecords(response);
        if(error||!records){SyncComplete(error?:@"Invalid show library",NO);return;}
        if([response[@"syncProtocol"] integerValue]!=5){SyncComplete(@"Update the native companion to v1.19 or later to sync variable defaults.",NO);return;}
        SyncServer=response[@"serverId"];SyncRecords=records;
        if(!SyncScreen()){SyncComplete(@"Sync paused while editing or performing",NO);return;}
        if(requested){if([SyncManualID isEqual:requested])SyncManualID=nil;SyncOne(requested,YES);return;}
        if(automatic){NSArray *ids=SyncIDs();for(NSUInteger i=0;i<ids.count;i++){NSUInteger at=(SyncCursor+i)%ids.count;NSString *identifier=ids[at];if(SyncEligible(identifier,NO)){SyncCursor=at+1;SyncOne(identifier,NO);return;}}}
        SyncComplete(@"Connected · select a show to sync or enable live sync",NO);
    });
}

@interface CSCompanion : CSThemedTable
@property(nonatomic,strong) NSArray *remote;
@property(nonatomic,strong) NSString *server;
@property(nonatomic,assign) BOOL busy;
@property(nonatomic,strong) NSArray *ids;
@property(nonatomic,strong) UILabel *status;
@end
@implementation CSCompanion
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"Laptop companion";self.remote=@[];self.tableView.rowHeight=CSRowHeight;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithTitle:@"Refresh" style:UIBarButtonItemStylePlain target:self action:@selector(fetch)];
    UIView *header=[[UIView alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,100)];
    self.status=[[UILabel alloc] initWithFrame:CGRectMake(CSPad,CSGap,header.bounds.size.width-2*CSPad,84)];self.status.autoresizingMask=UIViewAutoresizingFlexibleWidth;self.status.numberOfLines=0;self.status.font=[UIFont systemFontOfSize:15];self.status.textColor=Muted();self.status.text=@"Pair the companion, then select a sheet to sync both ways. Enable live sync individually.";[header addSubview:self.status];self.tableView.tableHeaderView=header;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(syncNotice:) name:SyncNotice object:nil];[self syncNotice:nil];
}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:YES animated:animated];[self syncNotice:nil];}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];[self fetch];}
- (void)dealloc{[[NSNotificationCenter defaultCenter] removeObserver:self];}
- (void)connectAddress:(NSString *)address key:(NSString *)key{
    if(!CompanionURL(address)||key.length<16||key.length>128){self.status.text=@"Invalid pairing details.";return;}
    NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setObject:address forKey:@"CueSheet.Companion.address"];[d setObject:key forKey:@"CueSheet.Companion.token"];SyncRecords=@[];SyncServer=nil;SyncManualID=nil;[SyncBlocked removeAllObjects];[self fetch];
}
- (void)acceptCode:(NSString *)code{NSDictionary *p=DecodePairing(code);if(!p){Alert(self,@"Invalid pairing code",@"Copy the entire CS1- code from the laptop, or scan its QR.");return;}[self connectAddress:p[@"address"] key:p[@"key"]];}
- (void)scanPair{
    CSPairScanner *v=[CSPairScanner new];__weak CSCompanion *weakSelf=self;v.selected=^(NSString *code){[weakSelf acceptCode:code];};UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:v];nav.modalPresentationStyle=UIModalPresentationFullScreen;ApplyChrome(nav);[self presentViewController:nav animated:YES completion:nil];
}
- (void)enterCode{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Enter pairing code" message:@"Copy or type the CS1- code from the desktop companion." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"CS1-…";f.autocorrectionType=UITextAutocorrectionTypeNo;f.autocapitalizationType=UITextAutocapitalizationTypeNone;f.spellCheckingType=UITextSpellCheckingTypeNo;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Connect" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self acceptCode:a.textFields.firstObject.text];}]];
    [self presentViewController:a animated:YES completion:nil];
}
- (void)pair{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Pair laptop" message:@"Open CueSheet Companion on the same trusted Wi-Fi." preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Scan QR code" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self scanPair];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Enter pairing code" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self enterCode];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Manual address and key" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self pairManual];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
- (void)pairManual{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Pair laptop" message:@"Enter the private IPv4 address and key shown in the desktop companion. Only use a trusted local network." preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"192.168.1.10:8765";f.text=PairAddress();f.autocorrectionType=UITextAutocorrectionTypeNo;f.autocapitalizationType=UITextAutocapitalizationTypeNone;}];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f){f.placeholder=@"Pairing key";f.text=PairToken();f.secureTextEntry=YES;f.autocorrectionType=UITextAutocorrectionTypeNo;f.autocapitalizationType=UITextAutocapitalizationTypeNone;}];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:@"Connect" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        NSString *address=Clean(a.textFields[0].text),*key=Clean(a.textFields[1].text);[self connectAddress:address key:key];
    }]];[self presentViewController:a animated:YES completion:nil];
}
- (void)fetch{SyncRefresh(nil,NO);}
- (void)syncNotice:(NSNotification *)notice{self.ids=SyncIDs();self.status.text=SyncMessage?:@"Pair the companion and select a sheet.";if(self.isViewLoaded)[self.tableView reloadData];}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t{return 2;}
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)section{return section?@"Cue sheets · two-way sync":@"Connection";}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return section?self.ids.count:1;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{
    UITableViewCell *c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];c.detailTextLabel.numberOfLines=2;c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;
    if(p.section==0){c.textLabel.text=@"Pair / change companion";c.detailTextLabel.text=PairAddress().length?PairAddress():@"Not connected";return c;}
    NSString *identifier=self.ids[p.row];NSDictionary *remote=SyncRemote(identifier),*local=LocalSheet(identifier),*show=local?:remote[@"show"];
    BOOL live=[show[@"liveSync"] boolValue];NSString *state=!local?@"Companion only":!remote?@"iPad only":local[@"syncServer"]&&![local[@"syncServer"] isEqual:SyncServer]?@"Linked elsewhere":SyncBlocked[identifier]?@"Conflict — review":DirtySheet(local)?@"Local edits":![local[@"syncRevision"] isEqual:remote[@"revision"]]?@"Update available":@"Up to date";
    c.textLabel.text=Str(show[@"name"]);c.detailTextLabel.text=[NSString stringWithFormat:@"%@ · %@ · %@",live?@"Live sync":@"Manual sync",state,remote?[NSString stringWithFormat:@"Revision %@",remote[@"revision"]]:@"Not shared"];return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{
    [t deselectRowAtIndexPath:p animated:YES];if(SyncBusy)return;if(!p.section){[self pair];return;}
    NSString *identifier=self.ids[p.row];NSDictionary *remote=SyncRemote(identifier);NSMutableDictionary *local=LocalSheet(identifier);BOOL live=[(local?:remote[@"show"])[@"liveSync"] boolValue];
    UIAlertController *a=[UIAlertController alertControllerWithTitle:Str((local?:remote[@"show"])[@"name"]) message:[NSString stringWithFormat:@"Sheet ID: %@\nSync now reconciles both versions.",identifier] preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Sync now" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{SyncRefresh(identifier,NO);});}]];
    [a addAction:[UIAlertAction actionWithTitle:live?@"Disable live sync":@"Enable live sync" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){
        NSMutableDictionary *sheet=LocalSheet(identifier);NSDictionary *record=SyncRemote(identifier);if(!sheet&&record&&SyncServer){ApplyRecord(record,SyncServer,nil,NO);sheet=LocalSheet(identifier);}if(!sheet)return;NSDictionary *before=EditSnapshot(sheet);sheet[@"liveSync"]=@(!live);RecordEdit(sheet,before,@"Live sync setting");[[CSStore shared] save];[self syncNotice:nil];dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.35*NSEC_PER_SEC)),dispatch_get_main_queue(),^{SyncRefresh(identifier,NO);});
    }]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];[self presentViewController:a animated:YES completion:nil];
}
@end

@interface CSLibrary : CSThemedTable <UISearchBarDelegate>
@property(nonatomic,strong) UISearchBar *search;
@property(nonatomic,strong) UIBarButtonItem *filterButton;
@property(nonatomic,strong) NSArray *visibleSheets;
@property(nonatomic,assign) NSInteger sortMode;
@property(nonatomic,strong) NSString *yearFilter;
@property(nonatomic,strong) NSString *typeFilter;
@property(nonatomic,assign) NSInteger dateFilter;
@property(nonatomic,strong) NSTimer *syncTimer;
@property(nonatomic,assign) BOOL syncing;
@property(nonatomic,strong) UIBarButtonItem *undoButton;
@property(nonatomic,strong) UIBarButtonItem *redoButton;
@end
@implementation CSLibrary
- (void)viewDidLoad{
    [super viewDidLoad];self.title=@"CueSheet";
    self.filterButton=[[UIBarButtonItem alloc] initWithTitle:@"Filter / Sort" style:UIBarButtonItemStylePlain target:self action:@selector(filters)];
    self.navigationItem.rightBarButtonItems=@[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addSheet)],self.filterButton];
    self.navigationItem.leftBarButtonItems=@[self.editButtonItem,[[UIBarButtonItem alloc] initWithTitle:@"Companion" style:UIBarButtonItemStylePlain target:self action:@selector(companion)]];self.tableView.rowHeight=88;
    self.undoButton=[[UIBarButtonItem alloc] initWithTitle:@"Undo" style:UIBarButtonItemStylePlain target:self action:@selector(undoLibrary)];self.redoButton=[[UIBarButtonItem alloc] initWithTitle:@"Redo" style:UIBarButtonItemStylePlain target:self action:@selector(redoLibrary)];self.toolbarItems=@[self.undoButton,[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil],self.redoButton];
    self.search=[[UISearchBar alloc] initWithFrame:CGRectMake(0,0,self.tableView.bounds.size.width,44)];self.search.placeholder=@"Search name, year, type or position";self.search.delegate=self;ThemeSearch(self.search);self.search.autocapitalizationType=UITextAutocapitalizationTypeNone;self.tableView.tableHeaderView=self.search;self.tableView.keyboardDismissMode=UIScrollViewKeyboardDismissModeOnDrag;
    NSUserDefaults *d=[NSUserDefaults standardUserDefaults];self.sortMode=[d integerForKey:@"CueSheet.Library.sort"];self.yearFilter=[d stringForKey:@"CueSheet.Library.year"]?:@"";self.typeFilter=[d stringForKey:@"CueSheet.Library.type"]?:@"";self.dateFilter=[d integerForKey:@"CueSheet.Library.date"];
}
- (void)viewWillAppear:(BOOL)animated{[super viewWillAppear:animated];[self.navigationController setToolbarHidden:NO animated:animated];[self refresh];}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];SyncRefresh(nil,YES);}

- (void)companion{[self.search resignFirstResponder];CSCompanion *vc=[[CSCompanion alloc] initWithStyle:UITableViewStyleGrouped];[self.navigationController pushViewController:vc animated:YES];}
- (void)saveFilters{NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setInteger:self.sortMode forKey:@"CueSheet.Library.sort"];[d setObject:self.yearFilter?:@"" forKey:@"CueSheet.Library.year"];[d setObject:self.typeFilter?:@"" forKey:@"CueSheet.Library.type"];[d setInteger:self.dateFilter forKey:@"CueSheet.Library.date"];}
- (void)refresh{
    self.undoButton.enabled=CanHistory(LibraryHistory,NO);self.redoButton.enabled=CanHistory(LibraryHistory,YES);self.undoButton.accessibilityLabel=[@"Undo " stringByAppendingString:HistoryTitle(LibraryHistory,NO)];self.redoButton.accessibilityLabel=[@"Redo " stringByAppendingString:HistoryTitle(LibraryHistory,YES)];NSMutableArray *visible=[NSMutableArray array];NSString *query=Clean(self.search.text);
    for(NSMutableDictionary *s in [CSStore shared].sheets){
        NSString *year=Str(s[@"showYear"]),*type=Str(s[@"showType"]);NSDate *date=s[@"createdAt"];
        if(self.yearFilter.length&&!([self.yearFilter isEqual:@"__unknown"]?!year.length:[year isEqual:self.yearFilter]))continue;
        if(self.typeFilter.length&&!([self.typeFilter isEqual:@"__unknown"]?!type.length:[type caseInsensitiveCompare:self.typeFilter]==NSOrderedSame))continue;
        if(self.dateFilter==3&&date)continue;if(self.dateFilter==1||self.dateFilter==2){NSTimeInterval span=(self.dateFilter==1?30.0:365.0)*86400;if(!date||[date timeIntervalSinceNow]<-span)continue;}
        NSString *haystack=[NSString stringWithFormat:@"%@ %@ %@ %@ %@",s[@"name"],year,type,PositionType(s),CreatedLabel(s)];
        if(query.length&&[haystack rangeOfString:query options:NSCaseInsensitiveSearch|NSDiacriticInsensitiveSearch].location==NSNotFound)continue;
        [visible addObject:s];
    }
    NSInteger mode=self.sortMode;
    [visible sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){
        NSComparisonResult r=NSOrderedSame;
        if(mode==0||mode==1){NSDate *x=a[@"createdAt"],*y=b[@"createdAt"];if(!x&&y)return NSOrderedDescending;if(x&&!y)return NSOrderedAscending;if(x&&y)r=mode==0?[y compare:x]:[x compare:y];}
        else if(mode==2||mode==3){r=[Str(a[@"name"]) localizedCaseInsensitiveCompare:Str(b[@"name"])];if(mode==3)r=(NSComparisonResult)(-r);}
        else if(mode==4||mode==5){NSString *x=Str(a[@"showYear"]),*y=Str(b[@"showYear"]);if(!x.length&&y.length)return NSOrderedDescending;if(x.length&&!y.length)return NSOrderedAscending;r=mode==4?[y compare:x]:[x compare:y];}
        else if(mode==6){NSString *x=Str(a[@"showType"]),*y=Str(b[@"showType"]);if(!x.length&&y.length)return NSOrderedDescending;if(x.length&&!y.length)return NSOrderedAscending;r=[x localizedCaseInsensitiveCompare:y];}
        return r==NSOrderedSame?[Str(a[@"name"]) localizedCaseInsensitiveCompare:Str(b[@"name"])]:r;
    }];
    self.visibleSheets=visible;[self.tableView reloadData];BOOL active=self.yearFilter.length||self.typeFilter.length||self.dateFilter;self.filterButton.title=active?@"Filter •":@"Filter / Sort";
    UILabel *l=[UILabel new];l.text=[CSStore shared].sheets.count?@"No shows match your filters.":@"Your cue sheets will appear here.\nTap + to create a show.";l.numberOfLines=0;l.textAlignment=NSTextAlignmentCenter;l.textColor=Muted();self.tableView.backgroundView=visible.count?nil:l;
}
- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text{[self refresh];}
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar{[searchBar resignFirstResponder];}
- (void)presentChoices:(NSString *)title choices:(NSArray *)choices selected:(NSInteger)selected done:(void (^)(NSInteger))done{
    UIAlertController *a=[UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    for(NSUInteger i=0;i<choices.count;i++){NSString *s=choices[i];if((NSInteger)i==selected)s=[s stringByAppendingString:@" ✓"];[a addAction:[UIAlertAction actionWithTitle:s style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){done(i);}]];}
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.barButtonItem=self.filterButton;[self presentViewController:a animated:YES completion:nil];
}
- (void)appearance{
    [self.search resignFirstResponder];NSUserDefaults *d=[NSUserDefaults standardUserDefaults];[d setBool:!Dark() forKey:ThemeKey];[d synchronize];
    [self applyTheme];ThemeSearch(self.search);[self refresh];
}
- (void)filters{
    [self.search resignFirstResponder];UIAlertController *a=[UIAlertController alertControllerWithTitle:@"Filter and sort shows" message:@"Filters combine with your search." preferredStyle:UIAlertControllerStyleActionSheet];
    [a addAction:[UIAlertAction actionWithTitle:@"Sort by…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self chooseSort];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Creation date…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self chooseDate];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Show year…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self chooseField:@"showYear"];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Show type…" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self chooseField:@"showType"];}]];
    [a addAction:[UIAlertAction actionWithTitle:Dark()?@"Appearance: switch to Light":@"Appearance: switch to Dark" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){[self appearance];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Clear all filters" style:UIAlertActionStyleDefault handler:^(UIAlertAction *x){self.yearFilter=@"";self.typeFilter=@"";self.dateFilter=0;self.search.text=@"";[self saveFilters];[self refresh];}]];
    [a addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];a.popoverPresentationController.barButtonItem=self.filterButton;[self presentViewController:a animated:YES completion:nil];
}
- (void)chooseSort{[self presentChoices:@"Sort shows" choices:@[@"Date created · newest first",@"Date created · oldest first",@"Show name · A–Z",@"Show name · Z–A",@"Show year · newest first",@"Show year · oldest first",@"Show type · A–Z"] selected:self.sortMode done:^(NSInteger i){self.sortMode=i;[self saveFilters];[self refresh];}];}
- (void)chooseDate{[self presentChoices:@"Creation date" choices:@[@"All dates",@"Last 30 days",@"Last 12 months",@"Unknown date"] selected:self.dateFilter done:^(NSInteger i){self.dateFilter=i;[self saveFilters];[self refresh];}];}
- (void)chooseField:(NSString *)key{
    NSMutableSet *set=[NSMutableSet set];for(NSDictionary *s in [CSStore shared].sheets){NSString *v=Str(s[key]);if(v.length)[set addObject:v];}
    NSArray *sorted=[[set allObjects] sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    NSMutableArray *values=[NSMutableArray arrayWithObjects:@"",@"__unknown",nil],*labels=[NSMutableArray arrayWithObjects:@"All",@"Not specified",nil];[values addObjectsFromArray:sorted];[labels addObjectsFromArray:sorted];
    BOOL isYear=[key isEqual:@"showYear"];NSString *current=isYear?self.yearFilter:self.typeFilter;NSUInteger index=[values indexOfObject:current];
    [self presentChoices:isYear?@"Show year":@"Show type" choices:labels selected:index==NSNotFound?-1:(NSInteger)index done:^(NSInteger i){if(isYear)self.yearFilter=values[i];else self.typeFilter=values[i];[self saveFilters];[self refresh];}];
}
- (void)stepLibrary:(BOOL)redo{
    [self.search resignFirstResponder];NSDictionary *entry=HistoryStack(LibraryHistory,redo).lastObject;if(!entry)return;
    void (^apply)(void)=^{if(!RestoreMembership(redo))Alert(self,@"History unavailable",@"The show no longer matches this history entry.");else{self.yearFilter=@"";self.typeFilter=@"";self.dateFilter=0;self.search.text=@"";[self saveFilters];}[self refresh];};
    if(MembershipRemoves(entry,redo))Confirm(self,redo?@"Redo removal?":@"Undo show creation?",@"This removes the show from the library. Its current contents are kept in edit history so you can restore it.",apply);else apply();
}
- (void)undoLibrary{[self stepLibrary:NO];}
- (void)redoLibrary{[self stepLibrary:YES];}
- (void)addSheet{[self.search resignFirstResponder];NSMutableDictionary *s=NewSheet(@"");__weak CSLibrary *weakSelf=self;ConfigureSheet(self,s,YES,^{CSLibrary *v=weakSelf;if(!v)return;[[CSStore shared].sheets addObject:s];RecordMembership(s,[CSStore shared].sheets.count-1,YES,@"Create show");[[CSStore shared] save];v.yearFilter=@"";v.typeFilter=@"";v.dateFilter=0;v.search.text=@"";[v saveFilters];[v refresh];[v open:s];});}
- (void)open:(NSMutableDictionary *)s{CSCues *vc=[[CSCues alloc] initWithStyle:UITableViewStylePlain];vc.sheet=s;[self.navigationController pushViewController:vc animated:YES];}
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)section{return self.visibleSheets.count;}
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p{
    UITableViewCell *c=[t dequeueReusableCellWithIdentifier:@"sheet"];if(!c)c=[[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"sheet"];
    NSDictionary *s=self.visibleSheets[p.row];c.textLabel.text=s[@"name"];c.textLabel.font=[UIFont boldSystemFontOfSize:22];c.textLabel.numberOfLines=1;
    NSInteger progress=[s[@"position"] integerValue];NSUInteger count=[s[@"cues"] count];NSString *resume=OnActBreak(s)?@" · End of act":progress>0&&progress<(NSInteger)count?[NSString stringWithFormat:@" · Resume %ld",(long)progress+1]:progress>0&&progress==(NSInteger)count?@" · Complete":@"";c.detailTextLabel.text=[NSString stringWithFormat:@"%@\n%lu cues · %ld × %@%@%@",ShowMetadata(s),(unsigned long)count,(long)PositionCount(s),PositionType(s),[s[@"liveSync"] boolValue]?@" · Live sync":s[@"syncServer"]?(DirtySheet(s)?@" · Local edits":@" · Linked"):@"",resume];c.detailTextLabel.numberOfLines=2;c.accessoryType=UITableViewCellAccessoryDisclosureIndicator;return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p{[t deselectRowAtIndexPath:p animated:YES];[self.search resignFirstResponder];[self open:self.visibleSheets[p.row]];}
- (void)tableView:(UITableView *)t commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)p{if(style==UITableViewCellEditingStyleDelete){id sheet=self.visibleSheets[p.row];Confirm(self,@"Delete cue sheet?",@"This removes the show and its cues. You can restore it with Undo in the library while history is retained.",^{NSUInteger at=[[CSStore shared].sheets indexOfObjectIdenticalTo:sheet];if(at!=NSNotFound){RecordMembership(sheet,at,NO,@"Delete show");[[CSStore shared].sheets removeObjectAtIndex:at];[[CSStore shared] save];[self refresh];}});}}
@end

@interface CSApp : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) NSTimer *liveTimer;
@end
@implementation CSApp
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options{
    self.window=[[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];self.window.backgroundColor=Canvas();CSLibrary *lib=[[CSLibrary alloc] initWithStyle:UITableViewStylePlain];UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:lib];ApplyChrome(nav);
    NSUserDefaults *d=[NSUserDefaults standardUserDefaults];NSString *active=[d stringForKey:ActiveShowKey];NSMutableDictionary *sheet=active.length?LocalSheet(active):nil;
    if(sheet&&[sheet[@"cues"] count]){CSCues *cues=[[CSCues alloc] initWithStyle:UITableViewStylePlain];cues.sheet=sheet;CSShow *show=[CSShow new];show.sheet=sheet;[nav setViewControllers:@[lib,cues,show] animated:NO];[nav setToolbarHidden:YES animated:NO];}
    else if(active){[d removeObjectForKey:ActiveShowKey];[d synchronize];}
    self.window.rootViewController=nav;[self.window makeKeyAndVisible];self.liveTimer=[NSTimer scheduledTimerWithTimeInterval:2.5 target:self selector:@selector(syncTick) userInfo:nil repeats:YES];return YES;
}
- (void)syncTick{SyncRefresh(nil,YES);}
- (void)flushSaves{[[CSStore shared] flush];FlushHistory();dispatch_sync(SaveQueue(),^{[[NSUserDefaults standardUserDefaults] synchronize];});}
- (void)applicationWillResignActive:(UIApplication *)app{[self flushSaves];}
- (void)applicationDidEnterBackground:(UIApplication *)app{[self flushSaves];}
- (void)applicationWillTerminate:(UIApplication *)app{[self flushSaves];}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass([CSApp class]));}}
