/*
Copyright 2026 The Brewbase course authors.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

package controller

import (
	"context"

	appsv1 "k8s.io/api/apps/v1"
	corev1 "k8s.io/api/core/v1"
	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/apimachinery/pkg/runtime"
	"k8s.io/apimachinery/pkg/util/intstr"
	ctrl "sigs.k8s.io/controller-runtime"
	"sigs.k8s.io/controller-runtime/pkg/client"
	"sigs.k8s.io/controller-runtime/pkg/controller/controllerutil"
	logf "sigs.k8s.io/controller-runtime/pkg/log"

	shopsv1 "example.com/brewbase-operator/api/v1"
)

// BrewbaseShopReconciler reconciles a BrewbaseShop object.
type BrewbaseShopReconciler struct {
	client.Client
	Scheme *runtime.Scheme
}

// +kubebuilder:rbac:groups=shops.brewbase.example.com,resources=brewbaseshops,verbs=get;list;watch;create;update;patch;delete
// +kubebuilder:rbac:groups=shops.brewbase.example.com,resources=brewbaseshops/status,verbs=get;update;patch
// +kubebuilder:rbac:groups=shops.brewbase.example.com,resources=brewbaseshops/finalizers,verbs=update
// +kubebuilder:rbac:groups=apps,resources=deployments,verbs=get;list;watch;create;update;patch;delete
// +kubebuilder:rbac:groups="",resources=services;configmaps,verbs=get;list;watch;create;update;patch;delete

// Reconcile makes one shop's ConfigMap, Deployment and Service match its spec, then reports status.
// It is idempotent: running it twice in a row changes nothing the second time.
func (r *BrewbaseShopReconciler) Reconcile(ctx context.Context, req ctrl.Request) (ctrl.Result, error) {
	log := logf.FromContext(ctx)

	var shop shopsv1.BrewbaseShop
	if err := r.Get(ctx, req.NamespacedName, &shop); err != nil {
		// Deleted: owner references let the garbage collector remove the children.
		return ctrl.Result{}, client.IgnoreNotFound(err)
	}

	labels := map[string]string{
		"app.kubernetes.io/name":     "brewbase-shop",
		"app.kubernetes.io/instance": shop.Name,
	}

	// 1. Menu ConfigMap
	cm := &corev1.ConfigMap{ObjectMeta: metav1.ObjectMeta{Name: shop.Name + "-menu", Namespace: shop.Namespace}}
	if _, err := controllerutil.CreateOrUpdate(ctx, r.Client, cm, func() error {
		cm.Labels = labels
		cm.Data = shop.Spec.Menu
		return controllerutil.SetControllerReference(&shop, cm, r.Scheme)
	}); err != nil {
		return ctrl.Result{}, err
	}

	// 2. Deployment
	dep := &appsv1.Deployment{ObjectMeta: metav1.ObjectMeta{Name: shop.Name, Namespace: shop.Namespace}}
	if _, err := controllerutil.CreateOrUpdate(ctx, r.Client, dep, func() error {
		dep.Labels = labels
		if dep.CreationTimestamp.IsZero() { // the selector is immutable: set it only on create
			dep.Spec.Selector = &metav1.LabelSelector{MatchLabels: labels}
		}
		replicas := shop.Spec.Replicas
		dep.Spec.Replicas = &replicas
		dep.Spec.Template.Labels = labels
		dep.Spec.Template.Spec.Containers = []corev1.Container{{
			Name:  "web",
			Image: "nginxinc/nginx-unprivileged:1.27-alpine",
			Ports: []corev1.ContainerPort{{ContainerPort: 8080}},
			VolumeMounts: []corev1.VolumeMount{{
				Name: "menu", MountPath: "/usr/share/nginx/html",
			}},
			ReadinessProbe: &corev1.Probe{ProbeHandler: corev1.ProbeHandler{
				HTTPGet: &corev1.HTTPGetAction{Path: "/", Port: intstr.FromInt32(8080)},
			}},
		}}
		dep.Spec.Template.Spec.Volumes = []corev1.Volume{{
			Name: "menu",
			VolumeSource: corev1.VolumeSource{ConfigMap: &corev1.ConfigMapVolumeSource{
				LocalObjectReference: corev1.LocalObjectReference{Name: cm.Name},
			}},
		}}
		return controllerutil.SetControllerReference(&shop, dep, r.Scheme)
	}); err != nil {
		return ctrl.Result{}, err
	}

	// 3. Service
	svc := &corev1.Service{ObjectMeta: metav1.ObjectMeta{Name: shop.Name, Namespace: shop.Namespace}}
	if _, err := controllerutil.CreateOrUpdate(ctx, r.Client, svc, func() error {
		svc.Labels = labels
		svc.Spec.Selector = labels
		svc.Spec.Ports = []corev1.ServicePort{{Port: 80, TargetPort: intstr.FromInt32(8080)}}
		return controllerutil.SetControllerReference(&shop, svc, r.Scheme)
	}); err != nil {
		return ctrl.Result{}, err
	}

	// 4. Status: observed state, written through the status subresource
	phase := "Progressing"
	if dep.Status.ReadyReplicas == shop.Spec.Replicas {
		phase = "Ready"
	}
	if shop.Status.Phase != phase || shop.Status.ReadyReplicas != dep.Status.ReadyReplicas {
		shop.Status.Phase = phase
		shop.Status.ReadyReplicas = dep.Status.ReadyReplicas
		if err := r.Status().Update(ctx, &shop); err != nil {
			return ctrl.Result{}, err
		}
	}
	log.Info("reconciled", "shop", shop.Name, "phase", phase)
	return ctrl.Result{}, nil
}

// SetupWithManager registers the controller: it watches shops and the children it owns, so a change
// to a Deployment (for example its ready count) triggers a reconcile of the owning shop.
func (r *BrewbaseShopReconciler) SetupWithManager(mgr ctrl.Manager) error {
	return ctrl.NewControllerManagedBy(mgr).
		For(&shopsv1.BrewbaseShop{}).
		Owns(&appsv1.Deployment{}).
		Owns(&corev1.Service{}).
		Owns(&corev1.ConfigMap{}).
		Named("brewbaseshop").
		Complete(r)
}
