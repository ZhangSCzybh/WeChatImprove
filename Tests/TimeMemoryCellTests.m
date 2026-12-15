// Run the actual message row with offscreen Catalyst UIKit. No live conversations.
#import <UIKit/UIKit.h>
#import "MemoryCell.inc"

static CGFloat Height(CSTimeMemoryCell *cell, CGFloat width) {
    CGSize size = [cell.contentView systemLayoutSizeFittingSize:CGSizeMake(width, 0)
        withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
    return size.height;
}

int main(void) { @autoreleasepool {
    UITableView *table = [[UITableView alloc] initWithFrame:CGRectMake(0,0,390,844) style:UITableViewStyleInsetGrouped];
    table.backgroundColor = UIColor.systemGroupedBackgroundColor;
    table.separatorInset = UIEdgeInsetsMake(0, 54, 0, 0);
    [table registerClass:CSTimeMemoryCell.class forCellReuseIdentifier:@"memory"];
    CSTimeMemoryCell *cell = [table dequeueReusableCellWithIdentifier:@"memory"];
    assert(cell);
    [cell displayMessage:@"明天一起吃饭" attribution:@"朋友  ·  18:30"];
    assert(!cell.attribution.hidden && cell.attribution.numberOfLines == 0);
    assert(cell.message.numberOfLines == 0 && cell.message.adjustsFontForContentSizeCategory);
    // Catalyst may add its own leading margin to both cells.
    [table registerClass:UITableViewCell.class forCellReuseIdentifier:@"reference"];
    UITableViewCell *reference = [table dequeueReusableCellWithIdentifier:@"reference"];
    reference.separatorInset = table.separatorInset;
    assert(cell.separatorInset.left == reference.separatorInset.left);
    for (NSNumber *appearance in @[@(UIUserInterfaceStyleLight), @(UIUserInterfaceStyleDark)]) {
        UITraitCollection *traits = [UITraitCollection traitCollectionWithUserInterfaceStyle:appearance.integerValue];
        UIColor *fill = [cell.backgroundColor resolvedColorWithTraitCollection:traits];
        assert([fill isEqual:[UIColor.secondarySystemGroupedBackgroundColor resolvedColorWithTraitCollection:traits]]);
        assert(![fill isEqual:[table.backgroundColor resolvedColorWithTraitCollection:traits]]);
    }
    CGFloat shortHeight = Height(cell,320);
    assert(shortHeight > 50);
    NSString *body = [@"回忆" stringByPaddingToLength:500 withString:@" 共同的回忆" startingAtIndex:0];
    [cell displayMessage:body attribution:@"好友  ·  11:00"];
    assert(Height(cell,320)>shortHeight && Height(cell,280)>Height(cell,380));
    [cell displayMessage:@"暂无记录" attribution:nil];
    assert(cell.attribution.hidden && !cell.attribution.text && !cell.accessibilityValue);
    assert(Height(cell,320)<shortHeight);
    puts("PASS UIKit memory row: grouped fill, light/dark contrast, multiline sizing, empty-state reuse");
    return 0;
} }
