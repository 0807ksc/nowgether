// Isolated storyboard sessions never persist demo actions.
if(scene) {
 const sample={id:100,who:0,pic:4,caption:'바다 앞에 도착!',tags:'#여름바다',pod:0,likes:0,when:'방금 전'};
 const scenes={
  drawer:()=>setDrawer(document.querySelector('.drawer'),true),follow:()=>{}, recommend:()=>action('recommend'), find:()=>move('find'),
  explore:()=>action('explore'),search:()=>{action('search');$('#query').value='바다';results('바다')},
  pods:()=>move('pod'), group:()=>group(0), post:()=>detail(post(1)),
  reply:()=>comments(1),camera:openCamera,coach:openCamera,arc:()=>openCamera('depth','arc'),dials:()=>openCamera('depth',true),tools:()=>openCamera('ev'),
  exposure:()=>openCamera('ev'),iso:()=>openCamera('iso'),depth:()=>openCamera('depth'),shutter:()=>openCamera('shutter'),zoom:openCamera,
  // Old bookmarks now lead to the same single photo camera.
  video:openCamera,night:openCamera,portrait:()=>openCamera('depth'),
  denied:()=>action('denied'),failed:()=>action('failed'),
  pending:()=>{
   state.mine=[
    {...sample,pending:true,releaseAt:Date.now()+1800000},
    {...sample,id:99,pic:8,caption:'딸기 듬뿍 🍓',tags:'#빙수',pod:6,pending:true,releaseAt:null},
    {...sample,id:98,pic:9,caption:'오늘의 작은 선물',tags:'#튤립',pod:null,pending:true,held:true,releaseAt:null}
   ];
   move('queue');
  },
  timing:()=>{move('queue');timingSheet()},
  edit:()=>{state.mine=[sample];render();action('edit:100')},
  profile:()=>move('user',1),friends,alerts:()=>move('bell'),
  saved:()=>{state.saved=[1,2,3];move('save')},
  me:()=>{state.mine=[sample];move('user',0)},history:()=>{state.mine=[sample];move('history')},
  protect:()=>action('options:1'),report:()=>action('report:1'),block:()=>action('block:1'),
  share:()=>action('share:1'), remove:()=>{state.mine=[sample];move('user',0);action('delete:100')}
 };
 if(Object.hasOwn(scenes,scene))scenes[scene]();
}
